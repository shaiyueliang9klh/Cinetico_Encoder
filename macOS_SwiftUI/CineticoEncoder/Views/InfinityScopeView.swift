//
//  InfinityScopeView.swift
//  CineticoEncoder
//

import SwiftUI

struct InfinityScopeView: View {
    let points: [Double]
    let displayMax: Double

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w >= 10, h >= 10 else { return }

            // Background
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(CineticoTheme.scopeBg))

            // Dashed center gridline
            var gridPath = Path()
            gridPath.move(to: CGPoint(x: 0, y: h / 2))
            gridPath.addLine(to: CGPoint(x: w, y: h / 2))
            context.stroke(
                gridPath,
                with: .color(CineticoTheme.scopeGrid),
                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
            )

            guard points.count >= 2 else { return }
            let safeMax = max(displayMax, 1.0)
            let scaleY = (h - 20) / safeMax
            let stepX = w / CGFloat(points.count - 1)

            var path = Path()
            let coords: [CGPoint] = points.enumerated().map { idx, val in
                let x = CGFloat(idx) * stepX
                let y = max(6, min(h - 6, h - CGFloat(val * scaleY) - 10))
                return CGPoint(x: x, y: y)
            }
            path.move(to: coords[0])
            for i in 1..<coords.count {
                let prev = coords[i - 1]
                let curr = coords[i]
                let mid = CGPoint(x: (prev.x + curr.x) / 2, y: (prev.y + curr.y) / 2)
                path.addQuadCurve(to: mid, control: prev)
            }
            if let last = coords.last {
                path.addLine(to: last)
            }

            context.stroke(
                path,
                with: .color(CineticoTheme.scopeLine),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            )
        }
    }
}
