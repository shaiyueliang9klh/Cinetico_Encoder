//
//  EncoderViewModel.swift
//  CineticoEncoder
//

import SwiftUI
import Combine
import AppKit
import UniformTypeIdentifiers

@MainActor
final class EncoderViewModel: ObservableObject {
    // Queue & Monitors
    @Published var tasks: [VideoTaskItem] = []
    @Published var monitorSlots: [MonitorSlotState] = []

    // Parameters (exact parity with Cinetico_Encoder.py)
    @Published var gpuEnabled: Bool = true
    @Published var keepMetadata: Bool = true
    @Published var hybridEnabled: Bool = false
    @Published var tenBitEnabled: Bool = false
    @Published var priority: ProcessPriority = .high
    @Published var concurrency: Int = 3
    @Published var quality: Double = 28
    @Published var codec: VideoCodec = .h264

    // Runtime state
    @Published var isRunning: Bool = false
    @Published var isCompletedState: Bool = false
    @Published var runStatusText: String = ""
    @Published var cacheDirectory: URL
    @Published var cacheLabel: String = "Checking Disk..."
    @Published var hardware: HardwareSummary

    // Boot & Overlays
    @Published var showSplash: Bool = true
    @Published var splashStatus: String = "INITIALIZING..."
    @Published var splashProgress: Double = 0.0
    @Published var showHelpSheet: Bool = false
    @Published var logSheetTaskID: UUID? = nil
    @Published var activeAlert: AlertPayload? = nil
    @Published var toast: (id: UUID, text: String, icon: String)? = nil
    @Published var showFireworks: Bool = false

    // Benchmark Mode Easter Egg (10x click Cinético + ?)
    @Published var titleClickCount: Int = 0
    @Published var benchmarkMode: Bool = false
    private var benchmarkOrigBytes: Int64 = 0
    private var benchmarkNewBytes: Int64 = 0

    private let supportedExtensions: Set<String> = ["mp4", "mkv", "mov", "avi", "ts", "flv", "wmv"]
    private let processTracker = ProcessTracker()
    private var batchTask: Task<Void, Never>? = nil
    private var sleepActivity: NSObjectProtocol? = nil
    private var stopRequested: Bool = false
    private var finishedCount: Int = 0
    private var toastDismissTask: Task<Void, Never>? = nil
    private var lastCodec: VideoCodec = .h264

    var qualityLabelTitle: String {
        gpuEnabled ? "QUALITY (CQ) / 固定量化" : "QUALITY (CRF) / 恒定速率"
    }

    var qualityDescription: String {
        QualityAnalyzer.describe(value: quality, codec: codec)
    }

    var actionButtonTitle: String {
        if isRunning {
            return "STOP / 停止"
        }
        if isCompletedState {
            return "EXECUTION FINISHED / 执行完成"
        }
        return benchmarkMode ? "EXECUTE BENCHMARK / 执行基准测试" : "START ENCODE / 启动编码"
    }

    init() {
        let hw = FFmpegRunner.detectHardware()
        self.hardware = hw
        self.concurrency = hw.recommendedWorkers

        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let defaultCache = downloads.appendingPathComponent("_Ultra_Smart_Cache_", isDirectory: true)
        self.cacheDirectory = defaultCache
        try? FileManager.default.createDirectory(at: defaultCache, withIntermediateDirectories: true)
        self.cacheLabel = Self.compactPathLabel(for: defaultCache)

        rebuildMonitorSlots()
        beginSleepPrevention()
        runBootSequence()
    }

    private func runBootSequence() {
        Task {
            splashStatus = "VERIFYING FFMPEG & FFPROBE..."
            splashProgress = 0.35
            try? await Task.sleep(for: .milliseconds(220))

            let hw = await Task.detached(priority: .userInitiated) {
                FFmpegRunner.detectHardware()
            }.value
            self.hardware = hw
            self.cacheLabel = Self.compactPathLabel(for: self.cacheDirectory)

            splashStatus = "SCANNING STORAGE ARCHITECTURE..."
            splashProgress = 0.8
            try? await Task.sleep(for: .milliseconds(220))

            splashStatus = "SYSTEM READY."
            splashProgress = 1.0
            try? await Task.sleep(for: .milliseconds(300))

            withAnimation(.easeOut(duration: 0.28)) {
                self.showSplash = false
            }
        }
    }

    private func beginSleepPrevention() {
        if sleepActivity == nil {
            sleepActivity = ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .userInitiated],
                reason: "Cinético Encoder batch encoding"
            )
        }
    }

    private func endSleepPrevention() {
        if let activity = sleepActivity {
            ProcessInfo.processInfo.endActivity(activity)
            sleepActivity = nil
        }
    }

    static func compactPathLabel(for url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = url.deletingLastPathComponent().path
        let compact = path.hasPrefix(home) ? path.replacingOccurrences(of: home, with: "~") : path
        return "缓存池: \(compact) (智能托管)"
    }

    // MARK: - Controls

    func toggleGPU() {
        gpuEnabled.toggle()
        if !gpuEnabled {
            hybridEnabled = false
            quality = max(16, quality - 5)
        } else {
            quality = min(40, quality + 5)
        }
    }

    func selectCodec(_ newCodec: VideoCodec) {
        let mapped = QualityAnalyzer.mappedQuality(from: lastCodec, to: newCodec, current: quality)
        codec = newCodec
        lastCodec = newCodec
        quality = mapped
    }

    func updateConcurrency(_ newValue: Int) {
        guard !isRunning else { return }
        concurrency = min(max(newValue, 1), 4)
        rebuildMonitorSlots()
    }

    func rebuildMonitorSlots() {
        var slots: [MonitorSlotState] = (1...concurrency).map { MonitorSlotState(id: $0, title: "通道 \($0) · 空闲") }
        if concurrency > 1 && concurrency % 2 != 0 {
            slots.append(MonitorSlotState.dummy(id: concurrency + 1))
        }
        monitorSlots = slots
    }

    func handleTitleClick() {
        titleClickCount += 1
    }

    func handleHelpClick() {
        if titleClickCount >= 10 {
            titleClickCount = 0
            benchmarkMode.toggle()
            if benchmarkMode {
                showToast("Benchmark Mode Activated / 基准测试模式已激活", icon: "⚙️")
                benchmarkOrigBytes = 0
                benchmarkNewBytes = 0
            } else {
                showToast("Benchmark Mode Deactivated / 基准测试模式已解除", icon: "⚙️")
            }
        } else {
            showHelpSheet = true
        }
    }

    func showToast(_ text: String, icon: String = "✨") {
        toastDismissTask?.cancel()
        let id = UUID()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            toast = (id, text, icon)
        }
        toastDismissTask = Task {
            try? await Task.sleep(for: .milliseconds(2500))
            if !Task.isCancelled && self.toast?.id == id {
                withAnimation(.easeOut(duration: 0.2)) {
                    self.toast = nil
                }
            }
        }
    }

    // MARK: - Import & Queue

    func openFileImporter() {
        let panel = NSOpenPanel()
        panel.title = "选择视频文件"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK {
            autoClearCompletedIfNeeded()
            addFiles(panel.urls)
        }
    }

    func selectCacheFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择缓存盘"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            let cacheURL = url.appendingPathComponent("_Ultra_Smart_Cache_", isDirectory: true)
            try? FileManager.default.createDirectory(at: cacheURL, withIntermediateDirectories: true)
            cacheDirectory = cacheURL
            cacheLabel = Self.compactPathLabel(for: cacheURL)
        }
    }

    func handleDrop(_ urls: [URL]) {
        autoClearCompletedIfNeeded()
        addFiles(urls)
    }

    private func autoClearCompletedIfNeeded() {
        guard !isRunning, !tasks.isEmpty else { return }
        if tasks.allSatisfy({ $0.phase == .done || $0.phase == .error }) {
            clearAll(showNotice: false)
        }
    }

    func addFiles(_ urls: [URL]) {
        if !isRunning {
            isCompletedState = false
            runStatusText = ""
        }

        var existing = Set(tasks.map { $0.sourceURL.standardizedFileURL })
        var added: [VideoTaskItem] = []

        for url in urls {
            let std = url.standardizedFileURL
            let ext = std.pathExtension.lowercased()
            guard supportedExtensions.contains(ext), !existing.contains(std) else { continue }
            let size = (try? FileManager.default.attributesOfItem(atPath: std.path)[.size] as? Int64) ?? 0
            added.append(VideoTaskItem(
                id: UUID(),
                index: 0,
                sourceURL: std,
                fileName: std.lastPathComponent,
                fileSizeBytes: size
            ))
            existing.insert(std)
        }

        guard !added.isEmpty else { return }

        let locked = tasks.filter { $0.isLocked }
        let mutable = (tasks.filter { !$0.isLocked } + added).sorted { $0.fileSizeBytes < $1.fileSizeBytes }
        var combined = locked + mutable
        for i in combined.indices {
            combined[i].index = i + 1
        }
        tasks = combined

        if isRunning {
            updateRunStatus()
            showToast("已添加 \(added.count) 个任务 (智能排序完成)", icon: "📥")
        }
    }

    func clearAll(showNotice: Bool = true) {
        stopRequested = true
        batchTask?.cancel()
        processTracker.terminateAll()
        isRunning = false
        isCompletedState = false
        runStatusText = ""
        finishedCount = 0
        tasks.removeAll()
        rebuildMonitorSlots()
        if showNotice {
            showToast("状态已完全重置", icon: "♻️")
        }
    }

    func toggleAction() {
        if isCompletedState {
            isCompletedState = false
            runStatusText = ""
            rebuildMonitorSlots()
            return
        }
        if isRunning {
            stopEncoding()
            return
        }
        guard !tasks.isEmpty else {
            activeAlert = AlertPayload(title: "提示", message: "请先拖入或导入视频文件！", isError: true)
            return
        }
        startEncoding()
    }

    func stopEncoding() {
        stopRequested = true
        batchTask?.cancel()
        processTracker.terminateAll()
        showToast("正在停止...", icon: "🛑")
    }

    private func updateRunStatus() {
        guard isRunning else { return }
        let total = tasks.count
        let current = min(finishedCount + 1, max(1, total))
        runStatusText = "任务队列: \(current) / \(total)"
    }

    // MARK: - Batch Execution

    func startEncoding() {
        stopRequested = false
        isRunning = true
        isCompletedState = false
        benchmarkOrigBytes = 0
        benchmarkNewBytes = 0
        finishedCount = 0
        rebuildMonitorSlots()
        beginSleepPrevention()

        for i in tasks.indices {
            if tasks[i].phase == .done {
                finishedCount += 1
            } else {
                tasks[i].phase = .ready
                tasks[i].statusText = "就绪 (SSD直读)"
                tasks[i].statusKind = .direct
                tasks[i].progress = 1.0
                tasks[i].logs.removeAll()
            }
        }
        updateRunStatus()

        let pendingSnapshots = tasks.filter { $0.phase != .done }
        let codecSnap = codec
        let gpuSnap = gpuEnabled
        let hybridSnap = hybridEnabled
        let tenBitSnap = tenBitEnabled
        let crfSnap = Int(quality.rounded())
        let keepMetaSnap = keepMetadata
        let qosSnap = priority.qualityOfService
        let maxWorkers = concurrency
        let bins = FFmpegRunner.resolveMediaBinaries()
        let cacheDir = cacheDirectory
        let isBenchmark = benchmarkMode
        let tracker = processTracker

        batchTask = Task.detached(priority: .userInitiated) { [weak self] in
            let allocator = SlotAllocator(count: maxWorkers)

            await withTaskGroup(of: Void.self) { group in
                var iterator = pendingSnapshots.makeIterator()
                var activeCount = 0

                func enqueueNext() {
                    guard !Task.isCancelled, let item = iterator.next() else { return }
                    activeCount += 1
                    group.addTask(priority: .userInitiated) {
                        let slotIdx = await allocator.acquire()
                        await Self.runSingleTask(
                            owner: self,
                            item: item,
                            slotIdx: slotIdx,
                            binaries: bins,
                            cacheDir: cacheDir,
                            codec: codecSnap,
                            usingGPU: gpuSnap,
                            hybridMode: hybridSnap,
                            use10Bit: tenBitSnap,
                            targetCRF: crfSnap,
                            keepMetadata: keepMetaSnap,
                            qos: qosSnap,
                            benchmark: isBenchmark,
                            tracker: tracker
                        )
                        await allocator.release(slotIdx)
                    }
                }

                while activeCount < maxWorkers {
                    let before = activeCount
                    enqueueNext()
                    if activeCount == before { break }
                }

                while await group.next() != nil {
                    activeCount -= 1
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }
                    enqueueNext()
                }
            }

            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.isRunning = false
                self.rebuildMonitorSlots()
                if self.stopRequested {
                    self.runStatusText = ""
                    self.showToast("任务已手动停止", icon: "🛑")
                } else {
                    self.isCompletedState = true
                    self.runStatusText = "Queue Execution Concluded / 队列执行完毕"
                    self.showFireworks = true
                    self.showToast("✨ 所有任务已完成 / All Tasks Finished! ✨", icon: "🏆")
                    if self.benchmarkMode {
                        let origGB = Double(self.benchmarkOrigBytes) / pow(1024, 3)
                        let newGB = Double(self.benchmarkNewBytes) / pow(1024, 3)
                        var msg = String(format: "测试队列完成！\n\n原视频总大小: %.2f GB\n压制后总大小: %.2f GB", origGB, newGB)
                        if self.benchmarkOrigBytes > 0 {
                            let ratio = (Double(self.benchmarkNewBytes) / Double(self.benchmarkOrigBytes)) * 100.0
                            msg += String(format: "\n\n压缩比: %.2f%% (节省 %.2f%% 空间)", ratio, 100.0 - ratio)
                        }
                        self.activeAlert = AlertPayload(title: "基准测试报告", message: msg, isError: false)
                    }
                }
            }
        }
    }

    nonisolated private static func runSingleTask(
        owner: EncoderViewModel?,
        item: VideoTaskItem,
        slotIdx: Int,
        binaries: MediaBinaries,
        cacheDir: URL,
        codec: VideoCodec,
        usingGPU: Bool,
        hybridMode: Bool,
        use10Bit: Bool,
        targetCRF: Int,
        keepMetadata: Bool,
        qos: QualityOfService,
        benchmark: Bool,
        tracker: ProcessTracker
    ) async {
        let shortName = item.fileName.count > 12 ? String(item.fileName.prefix(10)) + "..." : item.fileName

        await MainActor.run {
            owner?.updateTask(id: item.id) {
                $0.phase = .probing
                $0.statusText = "Probing Audio / 探测音频流"
                $0.statusKind = .reading
                $0.progress = 0.0
            }
            if slotIdx >= 0 {
                owner?.activateSlot(slotIdx, taskID: item.id, title: "运行中: \(shortName)", infoTag: "Initializing Pipeline / 初始化")
            }
        }

        let probe = FFmpegRunner.probeVideo(at: item.sourceURL, ffprobePath: binaries.ffprobePath)
        let baseName = item.sourceURL.deletingPathExtension().lastPathComponent
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        let dateStamp = formatter.string(from: Date())
        let finalURL = item.sourceURL.deletingLastPathComponent().appendingPathComponent("\(baseName)_Compressed_\(dateStamp).mp4")
        let tempURL = cacheDir.appendingPathComponent("TEMP_ENC_\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let spec = FFmpegRunner.buildFFmpegArguments(
            inputPath: item.sourceURL.path,
            outputPath: tempURL.path,
            codec: codec,
            usingGPU: usingGPU,
            hybridMode: hybridMode,
            use10Bit: use10Bit,
            targetCRF: targetCRF,
            hasAudio: probe.hasAudio,
            keepMetadata: keepMetadata,
            forceCPUDecode: probe.is422OrH26410Bit
        )

        let decodeLabel = spec.allowHWDecode ? "GPU" : (probe.is422OrH26410Bit ? "CPU(4:2:2)" : "CPU")
        let tag = "Enc: \(spec.finalHWEncode ? "GPU" : "CPU") | Dec: \(decodeLabel)"

        await MainActor.run {
            owner?.updateTask(id: item.id) {
                $0.phase = .encoding
                $0.statusText = "Encoding in Progress / 编码进行中"
                $0.statusKind = .accent
            }
            if slotIdx >= 0 {
                owner?.activateSlot(slotIdx, taskID: item.id, title: "运行中: \(shortName)", infoTag: tag)
            }
        }

        do {
            let code = try FFmpegRunner.runEncode(
                ffmpegPath: binaries.ffmpegPath,
                spec: spec,
                duration: probe.duration,
                qos: qos,
                tracker: tracker,
                onLog: { line in
                    Task { @MainActor in
                        owner?.appendLog(id: item.id, line: line)
                    }
                },
                onProgress: { update in
                    Task { @MainActor in
                        owner?.applyProgress(taskID: item.id, slotIdx: slotIdx, update: update)
                    }
                }
            )

            await MainActor.run {
                guard let owner = owner else { return }
                if slotIdx >= 0 {
                    owner.resetSlot(slotIdx)
                }
                if owner.stopRequested || Task.isCancelled {
                    owner.updateTask(id: item.id) {
                        $0.phase = .terminated
                        $0.statusText = "Process Terminated / 进程已终止"
                        $0.statusKind = .paused
                    }
                    return
                }
                if code == 0 {
                    let outSize = (try? FileManager.default.attributesOfItem(atPath: tempURL.path)[.size] as? Int64) ?? 0
                    if benchmark {
                        owner.benchmarkOrigBytes += item.fileSizeBytes
                        owner.benchmarkNewBytes += outSize
                        owner.updateTask(id: item.id) {
                            $0.phase = .done
                            $0.statusText = "Benchmark Complete / 基准测试完成"
                            $0.statusKind = .success
                            $0.progress = 1.0
                        }
                    } else {
                        if FileManager.default.fileExists(atPath: finalURL.path) {
                            try? FileManager.default.removeItem(at: finalURL)
                        }
                        try? FileManager.default.moveItem(at: tempURL, to: finalURL)
                        if keepMetadata {
                            if let attrs = try? FileManager.default.attributesOfItem(atPath: item.sourceURL.path) {
                                var restore: [FileAttributeKey: Any] = [:]
                                if let c = attrs[.creationDate] { restore[.creationDate] = c }
                                if let m = attrs[.modificationDate] { restore[.modificationDate] = m }
                                try? FileManager.default.setAttributes(restore, ofItemAtPath: finalURL.path)
                            }
                        }
                        var ratioStr = ""
                        if item.fileSizeBytes > 0 && outSize > 0 {
                            let saved = (1.0 - Double(outSize) / Double(item.fileSizeBytes)) * 100.0
                            ratioStr = saved >= 0 ? String(format: "(-%.1f%%)", saved) : String(format: "(+%.1f%%)", abs(saved))
                        }
                        owner.updateTask(id: item.id) {
                            $0.phase = .done
                            $0.finalOutputURL = finalURL
                            $0.statusText = "Task Resolved / 任务已终结 \(ratioStr)"
                            $0.statusKind = .success
                            $0.progress = 1.0
                        }
                    }
                } else {
                    owner.updateTask(id: item.id) {
                        $0.phase = .error
                        $0.statusText = "Encoding Exception / 编码异常"
                        $0.statusKind = .error
                    }
                }
                owner.finishedCount += 1
                owner.updateRunStatus()
            }
        } catch {
            await MainActor.run {
                if slotIdx >= 0 { owner?.resetSlot(slotIdx) }
                owner?.updateTask(id: item.id) {
                    $0.phase = .error
                    $0.statusText = "System Fault / 系统故障"
                    $0.statusKind = .error
                }
                owner?.finishedCount += 1
                owner?.updateRunStatus()
            }
        }
    }

    private func updateTask(id: UUID, _ mutate: (inout VideoTaskItem) -> Void) {
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            mutate(&tasks[idx])
        }
    }

    private func appendLog(id: UUID, line: String) {
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].appendLog(line)
        }
    }

    private func activateSlot(_ idx: Int, taskID: UUID, title: String, infoTag: String) {
        guard idx < monitorSlots.count else { return }
        monitorSlots[idx].isActive = true
        monitorSlots[idx].taskID = taskID
        monitorSlots[idx].title = title
        monitorSlots[idx].infoTag = infoTag
        monitorSlots[idx].points.removeAll()
        monitorSlots[idx].displayMax = 10.0
        monitorSlots[idx].targetMax = 10.0
    }

    private func applyProgress(taskID: UUID, slotIdx: Int, update: EncodeProgressUpdate) {
        updateTask(id: taskID) {
            $0.progress = max($0.progress, update.progress)
            if update.isFinalizing {
                $0.statusText = "📦 封装中..."
            }
        }
        guard slotIdx >= 0, slotIdx < monitorSlots.count, monitorSlots[slotIdx].taskID == taskID else { return }
        monitorSlots[slotIdx].addPoint(update.fps)
        monitorSlots[slotIdx].fpsText = String(format: "%.1f", update.fps)
        monitorSlots[slotIdx].progressPercent = Int((update.progress * 100.0).rounded())
        var eta = update.isFinalizing ? "Finalizing..." : "ETA: \(update.etaText)"
        if !update.estSizeText.isEmpty && !update.isFinalizing {
            eta += " | \(update.estSizeText)"
        }
        monitorSlots[slotIdx].etaText = eta
    }

    private func resetSlot(_ idx: Int) {
        guard idx < monitorSlots.count else { return }
        let chID = monitorSlots[idx].id
        monitorSlots[idx].reset(channelID: chID)
    }

    func shutdown() {
        stopRequested = true
        batchTask?.cancel()
        processTracker.terminateAll()
        endSleepPrevention()
    }
}

private actor SlotAllocator {
    private var freeSlots: [Int]

    init(count: Int) {
        self.freeSlots = Array(0..<max(0, count))
    }

    func acquire() async -> Int {
        while !Task.isCancelled {
            if !freeSlots.isEmpty {
                freeSlots.sort()
                return freeSlots.removeFirst()
            }
            try? await Task.sleep(for: .milliseconds(60))
        }
        return -1
    }

    func release(_ idx: Int) {
        guard idx >= 0, !freeSlots.contains(idx) else { return }
        freeSlots.append(idx)
        freeSlots.sort()
    }
}
