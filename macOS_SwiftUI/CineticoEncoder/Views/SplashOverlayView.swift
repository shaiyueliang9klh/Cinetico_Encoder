//
//  SplashOverlayView.swift
//  CineticoEncoder
//

import SwiftUI

struct SplashOverlayView: View {
    let status: String
    let progress: Double

    var body: some View {
        ZStack {
            Color(red: 0.043, green: 0.043, blue: 0.043)
                .ignoresSafeArea()

            HStack(spacing: 22) {
                Rectangle()
                    .fill(CineticoTheme.accent)
                    .frame(width: 6, height: 115)

                VStack(alignment: .leading, spacing: 6) {
                    Text("CINÉTICO")
                        .font(.system(size: 64, weight: .black))
                        .foregroundStyle(.white)
                    Text("E  N  C  O  D  E  R     P  R  O")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(CineticoTheme.accent)
                        .padding(.leading, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.leading, 80)
            .offset(y: -25)

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text(status.uppercased())
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.gray)
                        .padding(.trailing, 32)
                        .padding(.bottom, 16)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color(white: 0.1))
                        Rectangle()
                            .fill(CineticoTheme.accent)
                            .frame(width: geo.size.width * min(max(progress, 0), 1))
                            .animation(.easeOut(duration: 0.25), value: progress)
                    }
                }
                .frame(height: 3)
            }
        }
    }
}
