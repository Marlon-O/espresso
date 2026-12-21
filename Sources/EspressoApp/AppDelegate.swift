import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AppController?
    private var statusItem: StatusItemController?
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !CommandServer.anotherInstanceIsRunning() else { exit(0) }
        let controller = AppController()
        self.controller = controller
        statusItem = StatusItemController(controller: controller)
        controller.start()
        NSApp.mainMenu = Self.mainMenu()
        exitCleanlyOnSignals()
    }

    func applicationWillTerminate(_ notification: Notification) { controller?.shutDown() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let controller { SettingsWindow.show(controller) }
        return false
    }

    /// The lid override would survive an unhandled signal.
    private func exitCleanlyOnSignals() {
        for number in [SIGTERM, SIGINT, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.controller?.shutDown() }
                exit(0)
            }
            source.resume()
            signals.append(source)
        }
    }

    /// Never visible for a menu bar app, but it gives the Settings window its
    /// standard editing and close shortcuts.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title)
            for (name, action, key) in items { menu.addItem(withTitle: name, action: action, keyEquivalent: key) }
            let parent = NSMenuItem()
            parent.submenu = menu
            main.addItem(parent)
        }
        add("Espresso", [("Quit Espresso", #selector(NSApplication.terminate(_:)), "q")])
        add("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"),
                     ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"),
                     ("Select All", #selector(NSText.selectAll(_:)), "a")])
        add("Window", [("Close", #selector(NSWindow.performClose(_:)), "w")])
        return main
    }
}
