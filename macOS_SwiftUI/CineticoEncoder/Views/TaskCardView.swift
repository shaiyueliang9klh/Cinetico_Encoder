//
//  TaskCardView.swift
//  CineticoEncoder
//

import SwiftUI
import AppKit

struct TaskCardView: View {
    let task: VideoTaskItem
    let onShowLog: () -> Void

    private var statusColor: Color {
        switch task.statusKind {
        case .hint: return CineticoTheme.textHint
        case .accent: return CineticoTheme.accent
        case .direct: return CineticoTheme.direct
        case .reading: return CineticoTheme.reading
        case .moving: return CineticoTheme.moving
        case .success: return CineticoTheme.success
        case .error: return CineticoTheme.error
        case .paused: return CineticoTheme.paused
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(String(format: "%02d", task.index))
                    .font(.custom("Avenir Next Condensed", size: 24).bold())
                    .monospacedDigit()
                    .foregroundStyle(CineticoTheme.textHint)
                    .frame(width: 44, alignment: .center)

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.fileName)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CineticoTheme.textMain)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(task.statusText)
                        .font(.system(size: 10))
                        .foregroundStyle(statusColor)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                HStack(spacing: 5) {
                    Button(action: onShowLog) {
                        Text("📄")
                            .font(.system(size: 11))
                            .frame(width: 28, height: 22)
                            .background(CineticoTheme.cardBtnBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .help("查看任务日志")

                    Button(action: revealInFinder) {
                        Text("📂")
                            .font(.system(size: 11))
                            .frame(width: 28, height: 22)
                            .background(CineticoTheme.cardBtnBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .help("在访达 (Finder) 中定位")
                }
            }

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(CineticoTheme.progressTrack)
                    Capsule()
                        .fill(statusColor == CineticoTheme.textHint ? CineticoTheme.accent : statusColor)
                        .frame(width: max(0, geo.size.width * min(max(task.progress, 0), 1)))
                        .animation(.easeOut(duration: 0.15), value: task.progress)
                }
            }
            .frame(height: 6)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(CineticoTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func revealInFinder() {
        let target: URL
        if let out = task.finalOutputURL, FileManager.default.fileExists(atPath: out.path) {
            target = out
        } else {
            target = task.sourceURL
        }
        guard FileManager.default.fileExists(atPath: target.path) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }
}
