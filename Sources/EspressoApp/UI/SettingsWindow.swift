import AppKit
import EspressoCore
import SwiftUI

/// AppKit's standard preferences tabs around SwiftUI pages. SwiftUI's own
/// Settings scene is unreliable in apps without a Dock icon.
@MainActor
enum SettingsWindow {
    private static let pageSize = NSSize(width: 500, height: 560)
    private static var window: NSWindow?

    static func show(_ controller: AppController) {
        let window = window ?? make(controller)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    static func make(_ controller: AppController) -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(page("General", "gearshape", GeneralTab(controller: controller)))
        tabs.addTabViewItem(page("Rules", "checklist", RulesTab(controller: controller)))
        tabs.addTabViewItem(page("Shortcut", "command", ShortcutTab(controller: controller)))

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        // The toolbar overlaps the content view, so make room for it.
        let covered = window.contentRect(forFrameRect: window.frame).height - window.contentLayoutRect.height
        window.setContentSize(NSSize(width: pageSize.width, height: pageSize.height + covered))
        window.center()
        return window
    }

    private static func page<Page: View>(_ title: String, _ symbol: String, _ view: Page) -> NSTabViewItem {
        let host = NSHostingController(rootView: view.formStyle(.grouped)
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = [] // the window decides the size, not the page
        host.title = title // the window title follows the selected tab
        let item = NSTabViewItem(viewController: host)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }
}

extension AppController {
    /// A two-way binding to one setting that saves and applies on change.
    func binding<Value>(_ path: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: path] }, set: { value in self.update { $0[keyPath: path] = value } })
    }
}
