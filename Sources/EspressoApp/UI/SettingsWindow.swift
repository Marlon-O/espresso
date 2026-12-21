import AppKit
import EspressoCore
import SwiftUI

/// A plain window, because SwiftUI's Settings scene is unreliable in apps
/// without a Dock icon.
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(_ controller: AppController) {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller)))
            new.title = "Espresso Settings"
            new.styleMask = [.titled, .closable, .miniaturizable]
            new.isReleasedWhenClosed = false
            new.center()
            window = new
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        TabView {
            GeneralTab(controller: controller).tabItem { Label("General", systemImage: "gearshape") }
            RulesTab(controller: controller).tabItem { Label("Rules", systemImage: "list.bullet") }
            ShortcutTab(controller: controller).tabItem { Label("Shortcut", systemImage: "command") }
        }
        .formStyle(.grouped)
        .padding(.top, 8)
        .frame(width: 500, height: 560)
    }
}

extension AppController {
    /// A two-way binding to one setting that saves and applies on change.
    func binding<Value>(_ path: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: path] }, set: { value in self.update { $0[keyPath: path] = value } })
    }
}
