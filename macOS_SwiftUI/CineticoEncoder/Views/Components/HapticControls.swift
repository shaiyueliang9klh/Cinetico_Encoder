//
//  HapticControls.swift
//  CineticoEncoder
//

import SwiftUI
import AppKit

/// MacBook Trackpad Taptic Engine haptic controller with debounce.
@MainActor
final class EncoderHapticEngine {
    static let shared = EncoderHapticEngine()
    private var lastTickStep: Int?
    private var lastTriggerTime: TimeInterval = 0

    func triggerStepTick(currentStep: Int, isBoundary: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard currentStep != lastTickStep, (now - lastTriggerTime) > 0.016 else { return }
        lastTickStep = currentStep
        lastTriggerTime = now

        let pattern: NSHapticFeedbackManager.FeedbackPattern = isBoundary ? .levelChange : .alignment
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
    }

    func triggerImpact() {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}

/// Custom spring-animated slider with native Force Touch haptic ticks.
struct CineticoHapticSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var onEditingChanged: ((Bool) -> Void)? = nil

    @State private var isDragging: Bool = false
    @State private var isHovering: Bool = false

    private var normalizedProgress: Double {
        guard range.upperBound > range.lowerBound else { return 0 }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return (clamped - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    var body: some View {
        GeometryReader { geo in
            let trackWidth = max(1, geo.size.width)
            let thumbSize: CGFloat = isDragging ? 18 : (isHovering ? 16 : 14)
            let thumbX = CGFloat(normalizedProgress) * trackWidth

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(CineticoTheme.progressTrack)
                    .frame(height: isDragging ? 7 : 5)

                Capsule()
                    .fill(CineticoTheme.accent)
                    .frame(width: max(thumbSize / 2, thumbX), height: isDragging ? 7 : 5)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumbSize, height: thumbSize)
                    .shadow(color: Color.black.opacity(0.28), radius: isDragging ? 5 : 2, y: 1)
                    .overlay(
                        Circle()
                            .stroke(CineticoTheme.accent, lineWidth: isDragging ? 3 : 1.5)
                    )
                    .offset(x: min(max(0, thumbX - thumbSize / 2), trackWidth - thumbSize))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.78, blendDuration: 0.1), value: value)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isDragging)
            .animation(.easeOut(duration: 0.15), value: isHovering)
            .onHover { hovering in
                isHovering = hovering
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged?(true)
                            EncoderHapticEngine.shared.triggerImpact()
                        }
                        let rawProgress = min(max(0, Double(gesture.location.x / trackWidth)), 1.0)
                        let rawValue = range.lowerBound + rawProgress * (range.upperBound - range.lowerBound)
                        let steppedValue = (round((rawValue - range.lowerBound) / step) * step) + range.lowerBound
                        let finalValue = min(max(steppedValue, range.lowerBound), range.upperBound)

                        let currentTick = Int(round((finalValue - range.lowerBound) / step))
                        let isBound = (finalValue == range.lowerBound || finalValue == range.upperBound)
                        EncoderHapticEngine.shared.triggerStepTick(currentStep: currentTick, isBoundary: isBound)

                        withAnimation(.interactiveSpring(response: 0.20, dampingFraction: 0.80)) {
                            value = finalValue
                        }
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingChanged?(false)
                        EncoderHapticEngine.shared.triggerImpact()
                    }
            )
        }
        .frame(height: 22)
    }
}
