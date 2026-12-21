import AppKit
import EspressoCore
import SwiftUI

struct ShortcutTab: View {
    @ObservedObject var controller: AppController
    @State private var monitor: Any?
    @State private var hint: String?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        Form {
            Section {
                LabeledContent("Toggle Espresso") {
                    HStack {
                        Button(isRecording ? "Press keys…" : controller.settings.hotKey?.label ?? "Record Shortcut") {
                            if isRecording { stop() } else { record() }
                        }
                        if controller.settings.hotKey != nil, !isRecording {
                            Button("Clear") { controller.update { $0.hotKey = nil } }
                        }
                    }
                }
                if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
            } footer: {
                Text("Works in every app.").font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section("Terminal") {
                ForEach(["espresso on 2h", "espresso on until 18:00", "espresso off", "espresso status", "espresso run -- make"], id: \.self) {
                    Text($0).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private var message: String? {
        if isRecording { return hint ?? "Press Esc to cancel." }
        return controller.hotKeyFailed ? "macOS refused this shortcut. Another app may be using it." : nil
    }

    private func record() {
        hint = nil
        controller.suspendHotKey(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc
                stop()
            } else if let spec = HotKeySpec(event: event) {
                controller.update { $0.hotKey = spec }
                stop()
            } else {
                hint = "Include ⌘, ⌃ or ⌥, or use a function key."
            }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        controller.suspendHotKey(false)
    }
}
