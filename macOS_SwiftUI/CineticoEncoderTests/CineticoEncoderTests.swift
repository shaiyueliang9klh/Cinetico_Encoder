//
//  CineticoEncoderTests.swift
//  CineticoEncoderTests
//

import Foundation
import Testing
@testable import CineticoEncoder

struct CineticoEncoderTests {

    @Test func resolveMediaBinariesFindsWorkingTools() {
        let bins = FFmpegRunner.resolveMediaBinaries()
        #expect(FileManager.default.isExecutableFile(atPath: bins.ffmpegPath))
        #expect(FileManager.default.isExecutableFile(atPath: bins.ffprobePath))
    }

    @Test func nativeFreeMemoryIsPositive() {
        let freeGB = FFmpegRunner.freeMemoryGB()
        #expect(freeGB > 0.5)
    }

    @Test func qualityOffsetAndAnalysisMatchesPython() {
        #expect(QualityAnalyzer.mappedQuality(from: .h264, to: .h265, current: 24) == 26)
        #expect(QualityAnalyzer.mappedQuality(from: .h264, to: .av1, current: 24) == 36)
        #expect(QualityAnalyzer.mappedQuality(from: .av1, to: .h264, current: 36) == 24)
        #expect(QualityAnalyzer.describe(value: 23, codec: .h264).contains("Balanced"))
        #expect(QualityAnalyzer.describe(value: 25, codec: .h265).contains("Balanced"))
        #expect(QualityAnalyzer.describe(value: 35, codec: .av1).contains("Balanced"))
    }

    @Test func buildFFmpegArgumentsMatrix() {
        let hevc10 = FFmpegRunner.buildFFmpegArguments(
            inputPath: "in.mp4",
            outputPath: "out.mp4",
            codec: .h265,
            usingGPU: true,
            hybridMode: false,
            use10Bit: true,
            targetCRF: 26,
            hasAudio: true,
            keepMetadata: true
        )
        #expect(hevc10.finalHWEncode == true)
        #expect(hevc10.allowHWDecode == true)
        #expect(hevc10.arguments.contains("hevc_videotoolbox"))
        #expect(hevc10.arguments.contains("hvc1"))
        #expect(hevc10.arguments.contains("main10"))
        #expect(hevc10.arguments.contains("p010le"))

        let hybrid = FFmpegRunner.buildFFmpegArguments(
            inputPath: "in.mp4",
            outputPath: "out.mp4",
            codec: .h264,
            usingGPU: true,
            hybridMode: true,
            use10Bit: true,
            targetCRF: 28,
            hasAudio: true,
            keepMetadata: true
        )
        #expect(hybrid.finalHWEncode == true)
        #expect(hybrid.allowHWDecode == false)
        #expect(!hybrid.arguments.contains("-hwaccel"))
        #expect(hybrid.arguments.contains("h264_videotoolbox"))
        #expect(!hybrid.arguments.contains("p010le"))

        let av1 = FFmpegRunner.buildFFmpegArguments(
            inputPath: "in.mp4",
            outputPath: "out.mp4",
            codec: .av1,
            usingGPU: true,
            hybridMode: false,
            use10Bit: false,
            targetCRF: 34,
            hasAudio: true,
            keepMetadata: true
        )
        #expect(av1.finalHWEncode == false)
        #expect(av1.allowHWDecode == false)
        #expect(av1.arguments.contains("libsvtav1"))
        if let presetIdx = av1.arguments.firstIndex(of: "-preset") {
            #expect(av1.arguments[presetIdx + 1] == "6")
        } else {
            Issue.record("Expected -preset flag for libsvtav1")
        }

        let forceCPU = FFmpegRunner.buildFFmpegArguments(
            inputPath: "in.mov",
            outputPath: "out.mp4",
            codec: .h265,
            usingGPU: true,
            hybridMode: false,
            use10Bit: false,
            targetCRF: 28,
            hasAudio: false,
            keepMetadata: true,
            forceCPUDecode: true
        )
        #expect(forceCPU.finalHWEncode == true)
        #expect(forceCPU.allowHWDecode == false)
        #expect(!forceCPU.arguments.contains("-hwaccel"))
        #expect(forceCPU.arguments.contains("hevc_videotoolbox"))
    }

    @Test func endToEndEncodeVideoToolboxAndCPU() throws {
        let bins = FFmpegRunner.resolveMediaBinaries()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CineticoEncoderTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let srcURL = tempDir.appendingPathComponent("sample.mp4")
        let gen = Process()
        gen.executableURL = URL(fileURLWithPath: bins.ffmpegPath)
        gen.arguments = [
            "-y",
            "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=24:duration=1",
            "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
            "-c:v", "libx264", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-shortest", srcURL.path
        ]
        gen.standardOutput = FileHandle.nullDevice
        gen.standardError = FileHandle.nullDevice
        try gen.run()
        gen.waitUntilExit()
        #expect(gen.terminationStatus == 0)

        let srcProbe = FFmpegRunner.probeVideo(at: srcURL, ffprobePath: bins.ffprobePath)
        #expect(srcProbe.hasAudio == true)
        #expect(srcProbe.duration > 0.8)

        let tracker = ProcessTracker()
        let cases: [(String, VideoCodec, Bool, Bool, Bool, Int)] = [
            ("vt_h264_8bit", .h264, true, false, false, 28),
            ("vt_h265_8bit", .h265, true, false, false, 28),
            ("vt_h265_10bit", .h265, true, false, true, 28),
            ("vt_h264_hybrid", .h264, true, true, false, 28),
            ("cpu_h264", .h264, false, false, false, 24),
            ("cpu_h265", .h265, false, false, false, 26),
            ("cpu_av1", .av1, false, false, false, 34),
        ]

        for (name, codec, gpu, hybrid, bit10, crf) in cases {
            let outURL = tempDir.appendingPathComponent("\(name).mp4")
            let spec = FFmpegRunner.buildFFmpegArguments(
                inputPath: srcURL.path,
                outputPath: outURL.path,
                codec: codec,
                usingGPU: gpu,
                hybridMode: hybrid,
                use10Bit: bit10,
                targetCRF: crf,
                hasAudio: srcProbe.hasAudio,
                keepMetadata: true
            )
            let code = try FFmpegRunner.runEncode(
                ffmpegPath: bins.ffmpegPath,
                spec: spec,
                duration: srcProbe.duration,
                qos: .userInitiated,
                tracker: tracker,
                onLog: { _ in },
                onProgress: { _ in }
            )
            #expect(code == 0, "Encode failed for \(name)")
            #expect(FileManager.default.fileExists(atPath: outURL.path))
            let outProbe = FFmpegRunner.probeVideo(at: outURL, ffprobePath: bins.ffprobePath)
            #expect(outProbe.hasAudio == true, "Missing audio in \(name)")
            #expect(outProbe.duration > 0.8, "Invalid duration in \(name)")
        }
    }
}
