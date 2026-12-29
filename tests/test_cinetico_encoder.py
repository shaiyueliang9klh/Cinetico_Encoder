import os
import platform
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)

import Cinetico_Encoder as ce


class TestCineticoEncoder(unittest.TestCase):
    def test_resolve_media_binaries(self):
        ffmpeg_path, ffprobe_path = ce.resolve_media_binaries()
        self.assertTrue(os.path.isfile(ffmpeg_path) or shutil.which(ffmpeg_path), f"ffmpeg missing: {ffmpeg_path}")
        self.assertTrue(os.path.isfile(ffprobe_path) or shutil.which(ffprobe_path), f"ffprobe missing: {ffprobe_path}")

    def test_free_ram_and_caffeinate(self):
        free_gb = ce.get_free_ram_gb()
        self.assertIsInstance(free_gb, float)
        self.assertGreater(free_gb, 0.0)
        if platform.system() == "Darwin":
            self.assertGreater(free_gb, 4.0)
            ce.set_execution_state(True)
            proc = ce._mac_caffeinate_proc
            self.assertIsNotNone(proc)
            self.assertIsNone(proc.poll())
            time.sleep(0.15)
            ce.set_execution_state(False)
            proc.wait(timeout=3)
            self.assertIsNone(ce._mac_caffeinate_proc)
            self.assertIsNotNone(proc.poll())

    def test_build_ffmpeg_command_parity(self):
        # macOS GPU H.265 10-bit
        cmd, hw_enc, hw_dec = ce.build_ffmpeg_command(
            "ffmpeg", "in.mp4", "in.mp4", "out.mp4",
            codec_sel="H.265", using_gpu=True, hybrid_mode=False,
            use_10bit=True, target_crf=26, has_audio=True,
            target_platform="Darwin",
        )
        self.assertTrue(hw_enc)
        self.assertTrue(hw_dec)
        self.assertIn("hevc_videotoolbox", cmd)
        self.assertIn("hvc1", cmd)
        self.assertIn("main10", cmd)
        self.assertIn("p010le", cmd)

        # macOS HYBRID mode disables HW decode while keeping HW encode
        cmd_h, hw_enc_h, hw_dec_h = ce.build_ffmpeg_command(
            "ffmpeg", "in.mp4", "in.mp4", "out.mp4",
            codec_sel="H.264", using_gpu=True, hybrid_mode=True,
            use_10bit=True, target_crf=26, has_audio=True,
            target_platform="Darwin",
        )
        self.assertTrue(hw_enc_h)
        self.assertFalse(hw_dec_h)
        self.assertNotIn("-hwaccel", cmd_h)
        self.assertIn("h264_videotoolbox", cmd_h)
        self.assertNotIn("p010le", cmd_h)

        # macOS AV1 falls back to CPU libsvtav1 with numeric preset
        cmd_av1, hw_enc_av1, hw_dec_av1 = ce.build_ffmpeg_command(
            "ffmpeg", "in.mp4", "in.mp4", "out.mp4",
            codec_sel="AV1", using_gpu=True, hybrid_mode=False,
            use_10bit=False, target_crf=32, has_audio=True,
            target_platform="Darwin",
        )
        self.assertFalse(hw_enc_av1)
        self.assertFalse(hw_dec_av1)
        self.assertIn("libsvtav1", cmd_av1)
        idx = cmd_av1.index("-preset")
        self.assertEqual(cmd_av1[idx + 1], "6")

        # Windows CPU H.265 respects libx265 + hvc1
        cmd_win_cpu, _, _ = ce.build_ffmpeg_command(
            "ffmpeg", "in.mp4", "in.mp4", "out.mp4",
            codec_sel="H.265", using_gpu=False, hybrid_mode=False,
            use_10bit=False, target_crf=24, has_audio=True,
            target_platform="Windows",
        )
        self.assertIn("libx265", cmd_win_cpu)
        self.assertIn("hvc1", cmd_win_cpu)

        # Windows GPU H.265 10-bit uses NVENC + scale_cuda + hvc1
        cmd_win_gpu, _, _ = ce.build_ffmpeg_command(
            "ffmpeg", "in.mp4", "in.mp4", "out.mp4",
            codec_sel="H.265", using_gpu=True, hybrid_mode=False,
            use_10bit=True, target_crf=28, has_audio=True,
            target_platform="Windows",
        )
        self.assertIn("hevc_nvenc", cmd_win_gpu)
        self.assertIn("scale_cuda=format=p010le", cmd_win_gpu)
        self.assertIn("hvc1", cmd_win_gpu)

        # force_cpu_decode disables HW decode on macOS while keeping VideoToolbox encode
        cmd_force_cpu, hw_enc_fc, hw_dec_fc = ce.build_ffmpeg_command(
            "ffmpeg", "in.mov", "in.mov", "out.mp4",
            codec_sel="H.265", using_gpu=True, hybrid_mode=False,
            use_10bit=False, target_crf=28, has_audio=False,
            force_cpu_decode=True,
            target_platform="Darwin",
        )
        self.assertTrue(hw_enc_fc)
        self.assertFalse(hw_dec_fc)
        self.assertNotIn("-hwaccel", cmd_force_cpu)
        self.assertIn("hevc_videotoolbox", cmd_force_cpu)

    def test_haptic_engine_safe(self):
        ce.MacHapticEngine.trigger_step(25, is_boundary=False)
        ce.MacHapticEngine.trigger_step(10, is_boundary=True)
        ce.MacHapticEngine.trigger_impact()

    @unittest.skipUnless(platform.system() == "Darwin", "macOS VideoToolbox end-to-end tests")
    def test_end_to_end_encoding_macos(self):
        ffmpeg_path, ffprobe_path = ce.resolve_media_binaries()
        with tempfile.TemporaryDirectory(prefix="cinetico_enc_test_") as tmp:
            src = os.path.join(tmp, "sample.mp4")
            gen_cmd = [
                ffmpeg_path, "-y",
                "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=24:duration=1",
                "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
                "-c:v", "libx264", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-shortest", src,
            ]
            subprocess.run(gen_cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

            cases = [
                ("vt_h264_8bit", "H.264", True, False, False, 28),
                ("vt_h265_8bit", "H.265", True, False, False, 28),
                ("vt_h265_10bit", "H.265", True, False, True, 28),
                ("vt_h264_hybrid", "H.264", True, True, False, 28),
                ("cpu_h264", "H.264", False, False, False, 24),
                ("cpu_h265", "H.265", False, False, False, 26),
                ("cpu_av1", "AV1", False, False, False, 34),
            ]
            for name, codec, gpu, hybrid, bit10, crf in cases:
                with self.subTest(case=name):
                    out = os.path.join(tmp, f"{name}.mp4")
                    cmd, _, _ = ce.build_ffmpeg_command(
                        ffmpeg_path=ffmpeg_path,
                        input_video_source=src,
                        task_file=src,
                        output_file=out,
                        codec_sel=codec,
                        using_gpu=gpu,
                        hybrid_mode=hybrid,
                        use_10bit=bit10,
                        target_crf=crf,
                        has_audio=True,
                        keep_meta=True,
                        target_platform="Darwin",
                    )
                    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                    self.assertEqual(res.returncode, 0, msg=f"{name} failed:\n{res.stdout[-1200:]}")
                    self.assertTrue(os.path.exists(out))
                    self.assertGreater(os.path.getsize(out), 1000)

                    probe = subprocess.check_output(
                        [
                            ffprobe_path, "-v", "error",
                            "-show_entries", "stream=codec_type,codec_name",
                            "-of", "csv=p=0", out,
                        ],
                        text=True,
                    ).strip().lower()
                    self.assertIn("video", probe)
                    self.assertIn("audio", probe)


if __name__ == "__main__":
    unittest.main()
