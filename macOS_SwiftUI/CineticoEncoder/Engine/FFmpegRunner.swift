//
//  FFmpegRunner.swift
//  CineticoEncoder
//

import Foundation
import Darwin

nonisolated struct MediaBinaries: Sendable, Equatable {
    let ffmpegPath: String
    let ffprobePath: String
}

nonisolated struct EncodeProgressUpdate: Sendable {
    let fps: Double
    let progress: Double
    let etaText: String
    let estSizeText: String
    let isFinalizing: Bool
}

nonisolated struct EncodeCommandSpec: Sendable, Equatable {
    let arguments: [String]
    let finalHWEncode: Bool
    let allowHWDecode: Bool
}

nonisolated final class ProcessTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var active: [ObjectIdentifier: Process] = [:]

    func register(_ process: Process) {
        lock.lock()
        active[ObjectIdentifier(process)] = process
        lock.unlock()
    }

    func unregister(_ process: Process) {
        lock.lock()
        active.removeValue(forKey: ObjectIdentifier(process))
        lock.unlock()
    }

    func terminateAll() {
        lock.lock()
        let procs = Array(active.values)
        active.removeAll()
        lock.unlock()

        for proc in procs where proc.isRunning {
            proc.terminate()
            let pid = proc.processIdentifier
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) {
                if proc.isRunning {
                    kill(pid, SIGKILL)
                }
            }
        }
    }
}

nonisolated enum FFmpegRunner {

    static func resolveMediaBinaries() -> MediaBinaries {
        MediaBinaries(
            ffmpegPath: findBinary(named: "ffmpeg"),
            ffprobePath: findBinary(named: "ffprobe")
        )
    }

    private static func findBinary(named name: String) -> String {
        var candidates: [String] = []

        // 1. App Bundle Resources/bin
        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("bin/\(name)").path)
        }

        // 2. Homebrew standard locations
        candidates.append("/opt/homebrew/bin/\(name)")
        candidates.append("/usr/local/bin/\(name)")

        // 3. $PATH entries
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                candidates.append(String(dir) + "/\(name)")
            }
        }

        let fm = FileManager.default
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return name
    }

    /// Native Darwin Mach available memory check (zero subprocesses).
    static func freeMemoryGB() -> Double {
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024) * 0.5
        }

        let freePages = UInt64(stats.free_count) + UInt64(stats.inactive_count) + UInt64(stats.speculative_count)
        let freeBytes = Double(freePages) * Double(pageSize)
        return freeBytes / (1024.0 * 1024.0 * 1024.0)
    }

    static func detectHardware() -> HardwareSummary {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        let cpuDesc = cores >= 16
            ? "High-End CPU (\(cores) threads)."
            : (cores >= 8 ? "Modern CPU (\(cores) threads)." : "Standard CPU (\(cores) threads).")
        let bins = resolveMediaBinaries()
        return HardwareSummary(
            cpuDesc: cpuDesc,
            gpuDesc: "Apple Silicon / Metal (VideoToolbox).",
            recommendedWorkers: min(max(cores >= 8 ? 3 : 2, 1), 4),
            ffmpegPath: bins.ffmpegPath,
            ffprobePath: bins.ffprobePath,
            freeRAMGB: freeMemoryGB()
        )
    }

    /// Single fast JSON probe returning duration, audio presence, and 4:2:2 / H.264 10-bit flag.
    static func probeVideo(at url: URL, ffprobePath: String) -> VideoProbeResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffprobePath)
        process.arguments = [
            "-v", "error",
            "-show_entries", "format=duration:stream=codec_type,codec_name,pix_fmt",
            "-of", "json",
            url.path
        ]
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice
        defer { try? outPipe.fileHandleForReading.close() }

        do {
            try process.run()
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return VideoProbeResult(duration: 1.0, hasAudio: false, is422OrH26410Bit: false)
            }

            var duration = 1.0
            if let format = json["format"] as? [String: Any],
               let durStr = format["duration"] as? String,
               let dur = Double(durStr), dur > 0 {
                duration = dur
            }

            let hwDecodableCodecs: Set<String> = ["h264", "hevc", "prores", "vp9", "av1"]
            var hasAudio = false
            var isRiskyDecode = false
            if let streams = json["streams"] as? [[String: Any]] {
                for stream in streams {
                    let codecType = (stream["codec_type"] as? String ?? "").lowercased()
                    if codecType == "audio" {
                        hasAudio = true
                    } else if codecType == "video" {
                        let codecName = (stream["codec_name"] as? String ?? "").lowercased()
                        let pixFmt = (stream["pix_fmt"] as? String ?? "").lowercased()
                        if pixFmt.contains("422")
                            || pixFmt.contains("444")
                            || pixFmt.contains("rgb")
                            || pixFmt.contains("bgr")
                            || pixFmt.contains("gbr")
                            || (codecName.contains("h264") && pixFmt.contains("10"))
                            || !hwDecodableCodecs.contains(codecName) {
                            isRiskyDecode = true
                        }
                    }
                }
            }
            return VideoProbeResult(duration: duration, hasAudio: hasAudio, is422OrH26410Bit: isRiskyDecode)
        } catch {
            return VideoProbeResult(duration: 1.0, hasAudio: false, is422OrH26410Bit: false)
        }
    }

    /// 1:1 cross-platform FFmpeg argument builder matching Cinetico_Encoder.py.
    static func buildFFmpegArguments(
        inputPath: String,
        outputPath: String,
        codec: VideoCodec,
        usingGPU: Bool,
        hybridMode: Bool,
        use10Bit: Bool,
        targetCRF: Int,
        hasAudio: Bool,
        keepMetadata: Bool,
        forceCPUDecode: Bool = false
    ) -> EncodeCommandSpec {
        var finalHWEncode = usingGPU
        var allowHWDecode = usingGPU
        if hybridMode || forceCPUDecode {
            allowHWDecode = false
        }

        let vCodec: String
        if finalHWEncode {
            switch codec {
            case .h264:
                vCodec = "h264_videotoolbox"
            case .h265:
                vCodec = "hevc_videotoolbox"
            case .av1:
                vCodec = "libsvtav1"
                finalHWEncode = false
                allowHWDecode = false
            }
        } else {
            switch codec {
            case .h264: vCodec = "libx264"
            case .h265: vCodec = "libx265"
            case .av1: vCodec = "libsvtav1"
            }
        }

        var args: [String] = ["-y"]
        if allowHWDecode {
            args.append(contentsOf: ["-hwaccel", "videotoolbox"])
        }
        args.append(contentsOf: ["-i", inputPath, "-map", "0:v:0"])
        if hasAudio {
            args.append(contentsOf: ["-map", "0:a:0"])
        }
        args.append(contentsOf: ["-c:v", vCodec])

        let effective10Bit = (finalHWEncode && codec == .h264) ? false : use10Bit

        if finalHWEncode {
            let macQuality = max(20, min(100, Int(100.0 - (Double(targetCRF) * 2.2))))
            args.append(contentsOf: ["-q:v", "\(macQuality)"])
            if effective10Bit {
                args.append(contentsOf: ["-pix_fmt", "p010le"])
                if codec == .h265 {
                    args.append(contentsOf: ["-profile:v", "main10"])
                }
            } else {
                args.append(contentsOf: ["-pix_fmt", "yuv420p"])
            }
        } else {
            args.append(contentsOf: ["-pix_fmt", effective10Bit ? "yuv420p10le" : "yuv420p"])
            if vCodec == "libsvtav1" {
                args.append(contentsOf: ["-crf", "\(targetCRF)", "-preset", "6"])
            } else {
                args.append(contentsOf: ["-crf", "\(targetCRF)", "-preset", "medium"])
            }
        }

        if codec == .h265 {
            args.append(contentsOf: ["-tag:v", "hvc1"])
        }
        if hasAudio {
            args.append(contentsOf: ["-c:a", "aac", "-b:a", "320k"])
        }
        if keepMetadata {
            args.append(contentsOf: ["-map_metadata", "0"])
        }
        args.append(contentsOf: ["-progress", "pipe:1", "-nostats", outputPath])

        return EncodeCommandSpec(arguments: args, finalHWEncode: finalHWEncode, allowHWDecode: allowHWDecode)
    }

    static func runEncode(
        ffmpegPath: String,
        spec: EncodeCommandSpec,
        duration: Double,
        qos: QualityOfService,
        tracker: ProcessTracker,
        onLog: @Sendable @escaping (String) -> Void,
        onProgress: @Sendable @escaping (EncodeProgressUpdate) -> Void
    ) throws -> Int32 {
        try Task.checkCancellation()

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpegPath)
        process.arguments = spec.arguments
        process.qualityOfService = qos

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        defer { try? pipe.fileHandleForReading.close() }

        tracker.register(process)
        defer { tracker.unregister(process) }

        try process.run()

        let startTime = Date()
        var lastUIUpdate = Date.distantPast
        var maxProgress = 0.0
        var stats: [String: String] = [:]
        var buffer = ""
        let handle = pipe.fileHandleForReading

        while true {
            if Task.isCancelled {
                if process.isRunning { process.terminate() }
                break
            }
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            guard let text = String(data: chunk, encoding: .utf8) ?? String(data: chunk, encoding: .isoLatin1) else {
                continue
            }
            buffer.append(text)
            let lines = buffer.components(separatedBy: .newlines)
            buffer = lines.last ?? ""

            for raw in lines.dropLast() {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty else { continue }
                onLog(line)

                guard let eq = line.firstIndex(of: "=") else { continue }
                let key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
                let value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                stats[key] = value

                if key == "out_time_us" {
                    let now = Date()
                    if now.timeIntervalSince(lastUIUpdate) >= 0.1 {
                        let fps = Double(stats["fps"] ?? "0") ?? 0.0
                        let currentUs = Double(value) ?? 0.0
                        let rawProg = (currentUs / 1_000_000.0) / max(0.01, duration)
                        maxProgress = max(maxProgress, rawProg)
                        let clamped = min(0.99, maxProgress)

                        var eta = "--:--"
                        let elapsed = now.timeIntervalSince(startTime)
                        if clamped > 0.005 {
                            let rem = max(0, (elapsed / clamped) - elapsed)
                            eta = String(format: "%02d:%02d", Int(rem) / 60, Int(rem) % 60)
                        }

                        var estSize = ""
                        if clamped > 0.05,
                           let rawSize = stats["total_size"],
                           let bytes = Double(rawSize), bytes > 0 {
                            let estMB = (bytes / clamped) / (1024.0 * 1024.0)
                            estSize = String(format: "Est: %.1fMB", estMB)
                        }

                        onProgress(EncodeProgressUpdate(
                            fps: fps,
                            progress: clamped,
                            etaText: clamped >= 0.98 ? "Finalizing..." : eta,
                            estSizeText: clamped >= 0.98 ? "" : estSize,
                            isFinalizing: clamped >= 0.98
                        ))
                        lastUIUpdate = now
                    }
                }
            }
        }

        process.waitUntilExit()
        return process.terminationStatus
    }
}
