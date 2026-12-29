//
//  CineticoEncoderApp.swift
//  CineticoEncoder
//

import SwiftUI
import AppKit

@main
struct CineticoEncoderApp: App {
    @StateObject private var vm = EncoderViewModel()

    var body: some Scene {
        WindowGroup("Cinético Encoder") {
            EncoderMainView(vm: vm)
                .frame(minWidth: 1200, minHeight: 850)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    vm.shutdown()
                }
        }
        .defaultSize(width: 1300, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
