//
//  SidebarControlView.swift
//  CineticoEncoder
//

import SwiftUI

struct SidebarControlView: View {
    @ObservedObject var vm: EncoderViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header: Cinético + ? button
            HStack {
                Text("Cinético")
                    .font(.system(size: 36, weight: .black))
                    .foregroundStyle(vm.benchmarkMode ? CineticoTheme.benchmarkOrange : CineticoTheme.textMain)
                    .onTapGesture {
                        vm.handleTitleClick()
                    }
                Spacer()
                Button(action: vm.handleHelpClick) {
                    Text("?")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Color.gray)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("技术概览与操作指南")
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 5)

            // Cache Pool button
            Button(action: vm.selectCacheFolder) {
                Text(vm.cacheLabel)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(CineticoTheme.textHint)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .padding(.horizontal, 10)
                    .background(CineticoTheme.cacheBtnBg)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.vertical, 5)

            // Import / Reset buttons
            HStack(spacing: 10) {
                Button(action: vm.openFileImporter) {
                    Text("IMPORT / 导入")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(CineticoTheme.toolBtnBg)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    vm.clearAll()
                } label: {
                    Text("RESET / 重置")
                        .font(.system(size: 12))
                        .foregroundStyle(CineticoTheme.textSub)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .overlay(
                            Capsule().stroke(CineticoTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(vm.isRunning)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)

            // Task list or drop placeholder
            Group {
                if vm.tasks.isEmpty {
                    VStack(spacing: 14) {
                        Text("📂")
                            .font(.system(size: 40))
                        Text("Drag & Drop Video Files Here\n拖入视频文件开启任务")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(CineticoTheme.textHint)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(vm.tasks) { task in
                                TaskCardView(task: task) {
                                    vm.logSheetTaskID = task.id
                                }
                            }
                        }
                        .padding(.horizontal, 15)
                        .padding(.vertical, 6)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom Parameter Deck
            VStack(alignment: .leading, spacing: 10) {
                // 4 Feature Toggles
                HStack(spacing: 6) {
                    toggleButton(
                        title: "GPU ACCEL\n硬件加速",
                        isOn: vm.gpuEnabled,
                        isDisabled: false,
                        action: vm.toggleGPU
                    )
                    toggleButton(
                        title: "KEEP DATA\n保留信息",
                        isOn: vm.keepMetadata,
                        isDisabled: false,
                        action: { vm.keepMetadata.toggle() }
                    )
                    toggleButton(
                        title: "HYBRID\n异构分流",
                        isOn: vm.hybridEnabled,
                        isDisabled: !vm.gpuEnabled,
                        action: { vm.hybridEnabled.toggle() }
                    )
                    toggleButton(
                        title: "10-BIT\n高色深",
                        isOn: vm.tenBitEnabled,
                        isDisabled: false,
                        action: { vm.tenBitEnabled.toggle() }
                    )
                }

                // PRIORITY
                VStack(alignment: .leading, spacing: 4) {
                    Text("PRIORITY / 系统优先级")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                    segmentedRow(
                        items: ProcessPriority.allCases,
                        selected: vm.priority,
                        label: { $0.rawValue },
                        onSelect: { vm.priority = $0 }
                    )
                }

                // CONCURRENCY
                VStack(alignment: .leading, spacing: 4) {
                    Text("CONCURRENCY / 并发任务")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                    segmentedRow(
                        items: [1, 2, 3, 4],
                        selected: vm.concurrency,
                        label: { "\($0)" },
                        onSelect: { vm.updateConcurrency($0) }
                    )
                }

                // QUALITY SLIDER
                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.qualityLabelTitle)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                    HStack(spacing: 10) {
                        CineticoHapticSlider(value: $vm.quality, range: 10...51, step: 1)
                        Text("\(Int(vm.quality.rounded()))")
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(CineticoTheme.accent)
                            .frame(width: 28, alignment: .trailing)
                    }
                    Text(vm.qualityDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(CineticoTheme.textHint)
                        .lineLimit(1)
                }

                // CODEC
                VStack(alignment: .leading, spacing: 4) {
                    Text("CODEC / 编码格式")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                    segmentedRow(
                        items: VideoCodec.allCases,
                        selected: vm.codec,
                        label: { $0.rawValue },
                        onSelect: { vm.selectCodec($0) }
                    )
                }

                // Action Button
                Button(action: vm.toggleAction) {
                    Text(vm.actionButtonTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 55)
                        .background(actionButtonColor)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(20)
            .background(CineticoTheme.paramDeck)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .frame(width: 420)
        .background(CineticoTheme.panelLeft)
    }

    private var actionButtonColor: Color {
        if vm.isRunning { return CineticoTheme.stopRed }
        if vm.isCompletedState { return CineticoTheme.success }
        return CineticoTheme.accent
    }

    private func toggleButton(title: String, isOn: Bool, isDisabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            EncoderHapticEngine.shared.triggerImpact()
            action()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .foregroundStyle(
                    isDisabled ? CineticoTheme.controlDisabledText : (isOn ? .white : CineticoTheme.controlOffText)
                )
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    isDisabled ? CineticoTheme.controlDisabledBg : (isOn ? CineticoTheme.accent : CineticoTheme.controlOffBg)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }

    private func segmentedRow<T: Hashable>(
        items: [T],
        selected: T,
        label: @escaping (T) -> String,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.self) { item in
                let active = (item == selected)
                Button {
                    EncoderHapticEngine.shared.triggerImpact()
                    onSelect(item)
                } label: {
                    Text(label(item))
                        .font(.system(size: 11, weight: active ? .bold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(active ? .white : CineticoTheme.textMain)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(active ? CineticoTheme.accent : CineticoTheme.controlOffBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
