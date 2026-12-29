//
//  EncoderModels.swift
//  CineticoEncoder
//

import Foundation

nonisolated enum VideoCodec: String, CaseIterable, Identifiable, Sendable {
    case h264 = "H.264"
    case h265 = "H.265"
    case av1 = "AV1"

    var id: String { rawValue }

    var qualityOffset: Int {
        switch self {
        case .h264: return 0
        case .h265: return 2
        case .av1: return 12
        }
    }
}

nonisolated enum ProcessPriority: String, CaseIterable, Identifiable, Sendable {
    case normal = "NORMAL / 常规"
    case above = "ABOVE / 较高"
    case high = "HIGH / 高优先"

    var id: String { rawValue }

    var qualityOfService: QualityOfService {
        switch self {
        case .normal: return .utility
        case .above: return .userInitiated
        case .high: return .userInteractive
        }
    }
}

nonisolated enum TaskPhase: String, Equatable, Sendable {
    case pending
    case ready
    case probing
    case encoding
    case relocating
    case done
    case error
    case terminated
}

nonisolated enum TaskStatusKind: String, Equatable, Sendable {
    case hint
    case accent
    case direct
    case reading
    case moving
    case success
    case error
    case paused
}

nonisolated struct VideoTaskItem: Identifiable, Equatable, Sendable {
    let id: UUID
    var index: Int
    let sourceURL: URL
    let fileName: String
    let fileSizeBytes: Int64
    var statusText: String = "等待处理"
    var statusKind: TaskStatusKind = .hint
    var progress: Double = 0.0
    var phase: TaskPhase = .pending
    var finalOutputURL: URL? = nil
    var logs: [String] = []

    var isLocked: Bool {
        phase != .pending && phase != .terminated
    }

    mutating func appendLog(_ line: String) {
        if logs.count >= 2000 {
            logs.removeFirst(logs.count - 1999)
        }
        logs.append(line)
    }
}

nonisolated struct MonitorSlotState: Identifiable, Equatable, Sendable {
    let id: Int
    var isDummy: Bool = false
    var isActive: Bool = false
    var taskID: UUID? = nil
    var title: String = "通道 · 空闲"
    var infoTag: String = "等待任务..."
    var fpsText: String = "--"
    var etaText: String = "ETA: --:--"
    var progressPercent: Int = 0
    var points: [Double] = []
    var displayMax: Double = 10.0
    var targetMax: Double = 10.0

    mutating func reset(channelID: Int) {
        isActive = false
        taskID = nil
        title = "通道 \(channelID) · 空闲"
        infoTag = "等待任务..."
        fpsText = "--"
        etaText = "ETA: --:--"
        progressPercent = 0
        points.removeAll()
        displayMax = 10.0
        targetMax = 10.0
    }

    mutating func addPoint(_ value: Double) {
        points.append(max(0, value))
        if points.count > 100 {
            points.removeFirst(points.count - 100)
        }
        let maxVal = max(points.max() ?? 10.0, 10.0)
        targetMax = maxVal * 1.2
        displayMax += (targetMax - displayMax) * 0.25
    }

    static func dummy(id: Int) -> MonitorSlotState {
        MonitorSlotState(
            id: id,
            isDummy: true,
            isActive: false,
            title: "通道 · 未启用",
            infoTag: "Channel Disabled",
            fpsText: "--",
            etaText: "",
            progressPercent: -1
        )
    }
}

nonisolated struct HardwareSummary: Sendable, Equatable {
    var cpuDesc: String
    var gpuDesc: String
    var recommendedWorkers: Int
    var ffmpegPath: String
    var ffprobePath: String
    var freeRAMGB: Double
}

nonisolated struct AlertPayload: Identifiable, Equatable, Sendable {
    let id = UUID()
    let title: String
    let message: String
    let isError: Bool
}

nonisolated struct VideoProbeResult: Sendable, Equatable {
    var duration: Double
    var hasAudio: Bool
    var is422OrH26410Bit: Bool
}

nonisolated enum QualityAnalyzer {
    static func describe(value: Double, codec: VideoCodec) -> String {
        let normalized = Int(value.rounded()) - codec.qualityOffset
        if normalized <= 17 {
            return "💎 Archival / 极高画质 (体积极大)"
        } else if normalized <= 20 {
            return "✨ High Fidelity / 高保真 (适合收藏)"
        } else if normalized <= 24 {
            return "⚖️ Balanced / 标准平衡 (默认推荐)"
        } else if normalized <= 28 {
            return "📱 Compact / 紧凑分布 (适合分享)"
        } else if normalized <= 33 {
            return "💾 Low Bitrate / 低码率 (节省空间)"
        } else {
            return "🧱 Proxy / 预览代理 (画质损耗)"
        }
    }

    static func mappedQuality(from oldCodec: VideoCodec, to newCodec: VideoCodec, current: Double) -> Double {
        guard oldCodec != newCodec else { return current }
        let base = Int(current.rounded()) - oldCodec.qualityOffset
        let mapped = max(10, min(51, base + newCodec.qualityOffset))
        return Double(mapped)
    }
}
