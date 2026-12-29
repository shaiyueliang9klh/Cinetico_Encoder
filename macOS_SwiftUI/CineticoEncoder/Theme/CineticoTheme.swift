//
//  CineticoTheme.swift
//  CineticoEncoder
//

import SwiftUI
import AppKit

/// Adaptive Light/Dark palette matching Cinetico_Encoder.py 1:1.
enum CineticoTheme {
    private static func adaptive(light: String, dark: String) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }

    static let bgMain = adaptive(light: "#F3F3F3", dark: "#121212")
    static let panelLeft = adaptive(light: "#FFFFFF", dark: "#1A1A1A")
    static let panelRight = adaptive(light: "#F9F9F9", dark: "#0F0F0F")
    static let card = adaptive(light: "#F2F2F2", dark: "#2D2D2D")
    static let monitorCard = adaptive(light: "#FFFFFF", dark: "#181818")
    static let paramDeck = adaptive(light: "#F2F2F2", dark: "#222222")
    static let scopeBg = adaptive(light: "#F0F0F0", dark: "#0F0F0F")
    static let scopeGrid = adaptive(light: "#D0D0D0", dark: "#2A2A2A")

    static let border = adaptive(light: "#E0E0E0", dark: "#333333")
    static let monitorBorder = adaptive(light: "#D0D0D0", dark: "#333333")

    static let textMain = adaptive(light: "#333333", dark: "#FFFFFF")
    static let textSub = adaptive(light: "#555555", dark: "#888888")
    static let textHint = adaptive(light: "#888888", dark: "#AAAAAA")

    static let accent = Color(nsColor: NSColor(hex: "#3B8ED0"))
    static let accentHover = Color(nsColor: NSColor(hex: "#36719F"))
    static let scopeLine = Color(nsColor: NSColor(hex: "#00B894"))

    static let success = adaptive(light: "#27AE60", dark: "#2ECC71")
    static let error = adaptive(light: "#C0392B", dark: "#FF4757")
    static let ssdCache = adaptive(light: "#D35400", dark: "#E67E22")
    static let ram = adaptive(light: "#2980B9", dark: "#3498DB")
    static let readyRam = adaptive(light: "#16A085", dark: "#00B894")
    static let direct = adaptive(light: "#16A085", dark: "#1ABC9C")
    static let moving = adaptive(light: "#F39C12", dark: "#F1C40F")
    static let reading = adaptive(light: "#8E44AD", dark: "#9B59B6")
    static let paused = Color(nsColor: NSColor(hex: "#7F8C8D"))
    static let waiting = adaptive(light: "#95A5A6", dark: "#555555")

    static let controlOffBg = adaptive(light: "#EEEEEE", dark: "#333333")
    static let controlOffText = adaptive(light: "#888888", dark: "#999999")
    static let controlDisabledBg = adaptive(light: "#F5F5F5", dark: "#222222")
    static let controlDisabledText = adaptive(light: "#AAAAAA", dark: "#555555")
    static let toolBtnBg = adaptive(light: "#E0E0E0", dark: "#333333")
    static let cacheBtnBg = adaptive(light: "#E0E0E0", dark: "#252525")
    static let cardBtnBg = adaptive(light: "#E0E0E0", dark: "#444444")
    static let progressTrack = adaptive(light: "#E0E0E0", dark: "#444444")
    static let stopRed = adaptive(light: "#C0392B", dark: "#852222")
    static let benchmarkOrange = Color(nsColor: NSColor(hex: "#E67E22"))
}

private extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}
