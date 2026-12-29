//
//  EncoderMainView.swift
//  CineticoEncoder
//

import SwiftUI
import UniformTypeIdentifiers

struct EncoderMainView: View {
    @ObservedObject var vm: EncoderViewModel
    @State private var isDropTargeted: Bool = false

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                SidebarControlView(vm: vm)

                // Right LIVE MONITOR Panel
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 20) {
                        Text("LIVE MONITOR")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(CineticoTheme.textHint)

                        if !vm.runStatusText.isEmpty {
                            Text(vm.runStatusText)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(CineticoTheme.accent)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 30)
                    .padding(.top, 25)
                    .padding(.bottom, 12)

                    GeometryReader { geo in
                        let realCount = vm.monitorSlots.filter { !$0.isDummy }.count
                        let useGrid = geo.size.height < CGFloat(realCount * 340) && realCount > 1

                        if useGrid {
                            let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(vm.monitorSlots) { slot in
                                    MonitorChannelCard(slot: slot)
                                        .frame(height: max(220, (geo.size.height - 26) / ceil(Double(vm.monitorSlots.count) / 2.0)))
                                }
                            }
                            .padding(.horizontal, 25)
                            .padding(.bottom, 18)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(vm.monitorSlots.filter { !$0.isDummy }) { slot in
                                    MonitorChannelCard(slot: slot)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                            }
                            .padding(.horizontal, 25)
                            .padding(.bottom, 18)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CineticoTheme.panelRight)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isDropTargeted ? CineticoTheme.accent : Color.clear, lineWidth: 3)
                    .padding(4)
            )
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
                return true
            }

            if vm.showFireworks {
                FireworksOverlayView {
                    vm.showFireworks = false
                }
            }

            if let toast = vm.toast {
                VStack {
                    Spacer()
                    ToastBannerView(icon: toast.icon, text: toast.text)
                        .padding(.bottom, 28)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if vm.showSplash {
                SplashOverlayView(status: vm.splashStatus, progress: vm.splashProgress)
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: $vm.showHelpSheet) {
            HelpSheetView(hardware: vm.hardware)
        }
        .sheet(item: Binding(
            get: { vm.tasks.first(where: { $0.id == vm.logSheetTaskID }) },
            set: { vm.logSheetTaskID = $0?.id }
        )) { task in
            TaskLogSheetView(task: task)
        }
        .alert(item: $vm.activeAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []

        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let valid = url {
                    lock.lock()
                    urls.append(valid)
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            if !urls.isEmpty {
                vm.handleDrop(urls)
            }
        }
    }
}
