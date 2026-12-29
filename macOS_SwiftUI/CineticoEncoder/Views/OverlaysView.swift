//
//  OverlaysView.swift
//  CineticoEncoder
//

import SwiftUI

struct FireworksOverlayView: View {
    let onFinished: () -> Void

    private struct Particle {
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        var grav: Double
        var size: Double
        var color: Color
        var life: Double
        var decay: Double
    }

    @State private var startDate = Date()
    @State private var particles: [Particle] = []

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let elapsed = timeline.date.timeIntervalSince(startDate)
                Canvas { context, size in
                    let t = elapsed * 60.0
                    for p in particles {
                        let life = p.life - p.decay * t
                        guard life > 0.05 else { continue }
                        let drag = pow(0.96, t)
                        let px = p.x + p.vx * ((1 - drag) / 0.04)
                        let py = p.y + p.vy * t + 0.5 * p.grav * t * t
                        let prevT = max(0, t - 1)
                        let prevDrag = pow(0.96, prevT)
                        let tx = p.x + p.vx * ((1 - prevDrag) / 0.04)
                        let ty = p.y + p.vy * prevT + 0.5 * p.grav * prevT * prevT

                        var path = Path()
                        path.move(to: CGPoint(x: tx, y: ty))
                        path.addLine(to: CGPoint(x: px, y: py))
                        context.stroke(
                            path,
                            with: .color(p.color.opacity(life)),
                            style: StrokeStyle(lineWidth: max(1, p.size * life), lineCap: .round)
                        )
                    }
                }
            }
            .allowsHitTesting(false)
            .onAppear {
                let palette: [Color] = [CineticoTheme.accent, .yellow, .red, .green, .purple, .cyan, .pink, .white]
                let w = Double(geo.size.width)
                let h = Double(geo.size.height)
                var list: [Particle] = []
                for _ in 0..<140 {
                    list.append(Particle(
                        x: Double.random(in: -40...100),
                        y: h + Double.random(in: 0...30),
                        vx: Double.random(in: 6...26),
                        vy: Double.random(in: -42 ... -22),
                        grav: 0.9,
                        size: Double.random(in: 3...8),
                        color: palette.randomElement() ?? .cyan,
                        life: 1.0,
                        decay: Double.random(in: 0.015...0.030)
                    ))
                    list.append(Particle(
                        x: Double.random(in: (w - 100)...(w + 40)),
                        y: h + Double.random(in: 0...30),
                        vx: Double.random(in: -26 ... -6),
                        vy: Double.random(in: -42 ... -22),
                        grav: 0.9,
                        size: Double.random(in: 3...8),
                        color: palette.randomElement() ?? .cyan,
                        life: 1.0,
                        decay: Double.random(in: 0.015...0.030)
                    ))
                }
                particles = list
                startDate = Date()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                    onFinished()
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct ToastBannerView: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Text(icon).font(.system(size: 16))
            Text(text)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color(red: 0.14, green: 0.14, blue: 0.14).opacity(0.95))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.gray.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }
}

struct TaskLogSheetView: View {
    let task: VideoTaskItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("日志诊断 - \(task.fileName)")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                Text(task.logs.isEmpty ? "暂无日志产生..." : task.logs.joined(separator: "\n"))
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .background(CineticoTheme.monitorCard)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(18)
        .frame(width: 720, height: 500)
        .background(CineticoTheme.bgMain)
    }
}
