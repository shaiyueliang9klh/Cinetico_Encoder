//
//  HelpSheetView.swift
//  CineticoEncoder
//

import SwiftUI

struct HelpSheetView: View {
    let hardware: HardwareSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cinético Technical Overview")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                    Text("Cinético 技术概览与操作指南")
                        .font(.system(size: 16))
                        .foregroundStyle(CineticoTheme.textSub)
                }
                Spacer()
                Button("完成 / Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 32)
            .padding(.top, 28)
            .padding(.bottom, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectionHeader("0. Smart Optimization Guide", "智能并发设置建议")
                    helpCard(
                        title: "Detected Hardware / 检测结果",
                        en: "\(hardware.cpuDesc)\n\(hardware.gpuDesc)\nAvailable RAM: \(String(format: "%.1f GB", hardware.freeRAMGB))",
                        cn: "FFmpeg: \(hardware.ffmpegPath)\nFFprobe: \(hardware.ffprobePath)"
                    )
                    helpCard(
                        title: "Recommendation / 推荐并发",
                        en: "Optimal Worker Count: \(hardware.recommendedWorkers)",
                        cn: "建议将并发数设置为: \(hardware.recommendedWorkers)"
                    )

                    sectionHeader("I. Functional Modules", "功能模块详解")
                    helpCard(
                        title: "Hardware Acceleration / GPU ACCEL",
                        en: "Utilizes Apple VideoToolbox (macOS) or NVIDIA NVENC (Windows) circuits for high-throughput encoding.",
                        cn: "调用 Apple VideoToolbox 硬件编码引擎，显著提升吞吐量并降低能耗。"
                    )
                    helpCard(
                        title: "Heterogeneous Offloading / HYBRID",
                        en: "Forces CPU Decoding + GPU Encoding for stability on tricky pixel formats (e.g., 10-bit 4:2:2).",
                        cn: "强制使用 CPU 解码 + GPU 编码，兼顾并发流水线效率与兼容性。"
                    )
                    helpCard(
                        title: "Codecs / 编码标准 (H.264 / H.265 / AV1)",
                        en: "H.264 for universal compatibility, H.265 (tagged hvc1) for 4K/HDR archiving, AV1 (libsvtav1) for max compression.",
                        cn: "H.264 兼容性最强；H.265 自动写入 hvc1 标签适配 QuickTime；AV1 自动使用 libsvtav1 软编获得极致压缩比。"
                    )
                    helpCard(
                        title: "Color Depth / 色彩深度 (8-Bit / 10-Bit)",
                        en: "10-Bit eliminates banding in gradients. H.265 VideoToolbox outputs main10 p010le.",
                        cn: "10-Bit 可消除天空/渐变色彩断层；H.265 硬件编码自动启用 main10 配置。"
                    )
                    helpCard(
                        title: "Rate Control / 码率控制 (CRF / CQ)",
                        en: "GPU Mode uses Constant Quantization (CQ). CPU Mode uses Constant Rate Factor (CRF). Switching codecs maps the scale automatically.",
                        cn: "GPU 模式使用固定量化 (CQ)，CPU 模式使用恒定速率因子 (CRF)，切换编码器时自动换算等效画质。"
                    )
                    helpCard(
                        title: "Process Priority & Metadata",
                        en: "PRIORITY maps to native macOS QoS classes. KEEP DATA preserves original metadata and file timestamps.",
                        cn: "PRIORITY 映射为 macOS 原生 QoS 调度等级；KEEP DATA 保留原片元数据与创建/修改时间。"
                    )
                }
                .padding(28)
            }
        }
        .frame(width: 820, height: 680)
        .background(CineticoTheme.bgMain)
    }

    private func sectionHeader(_ en: String, _ cn: String) -> some View {
        HStack(spacing: 10) {
            Rectangle().fill(CineticoTheme.accent).frame(width: 5, height: 22)
            Text(en).font(.system(size: 18, weight: .bold)).foregroundStyle(CineticoTheme.textMain)
            Text(cn).font(.system(size: 14, weight: .bold)).foregroundStyle(CineticoTheme.textSub)
        }
        .padding(.top, 10)
    }

    private func helpCard(title: String, en: String, cn: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(CineticoTheme.accent)
            Text(en)
                .font(.system(size: 12))
                .foregroundStyle(CineticoTheme.textMain)
            Text(cn)
                .font(.system(size: 12))
                .foregroundStyle(CineticoTheme.textSub)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CineticoTheme.panelLeft)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
