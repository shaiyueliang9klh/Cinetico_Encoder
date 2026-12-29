//
//  MonitorChannelCard.swift
//  CineticoEncoder
//

import SwiftUI

struct MonitorChannelCard: View {
    let slot: MonitorSlotState

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(slot.title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(slot.isDummy ? CineticoTheme.textHint : (slot.isActive ? CineticoTheme.accent : CineticoTheme.textSub))
                    .lineLimit(1)
                Spacer()
                Text(slot.infoTag)
                    .font(.system(size: 11))
                    .foregroundStyle(CineticoTheme.textHint)
                    .lineLimit(1)
            }
            .padding(.horizontal, 15)
            .padding(.top, 10)

            // Oscilloscope
            InfinityScopeView(points: slot.points, displayMax: slot.displayMax)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 2)
                .padding(.vertical, 5)

            // Bottom telemetry baseline
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                Text(slot.fpsText)
                    .font(.custom("Avenir Next Condensed", size: 22).bold())
                    .monospacedDigit()
                    .foregroundStyle(slot.isActive ? CineticoTheme.textMain : CineticoTheme.textHint)
                    .frame(minWidth: 42, alignment: .trailing)

                Text("FPS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(CineticoTheme.textHint)
                    .padding(.leading, 4)

                Spacer(minLength: 8)

                if !slot.etaText.isEmpty {
                    Text(slot.etaText)
                        .font(.system(size: 12, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(slot.isActive ? CineticoTheme.success : CineticoTheme.textSub)
                        .padding(.trailing, 15)
                        .lineLimit(1)
                }

                Text(slot.progressPercent < 0 ? "--" : "\(slot.progressPercent)%")
                    .font(.system(size: 16, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(slot.isActive ? CineticoTheme.accent : CineticoTheme.textHint)
            }
            .padding(.horizontal, 15)
            .padding(.top, 5)
            .padding(.bottom, 12)
        }
        .background(CineticoTheme.monitorCard)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(slot.isDummy ? CineticoTheme.border : CineticoTheme.monitorBorder, lineWidth: 1)
        )
    }
}
