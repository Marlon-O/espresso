import AppKit
import EspressoCore

/// The cup in the menu bar: left-click toggles, right-click opens the menu.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let controller: AppController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var headline: NSMenuItem?
    private var ticker: Timer?

    init(controller: AppController) {
        self.controller = controller
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        // Assigning item.menu permanently would make left-click open it too.
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        controller.onUpdate = { [weak self] in self?.update() }
        controller.onBlocked = { [weak self] in self?.openMenu() }
        update()
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            openMenu()
        } else {
            controller.toggle()
        }
    }

    private func openMenu() {
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    // MARK: - Cup and countdown

    private func update() {
        let counting = controller.isAwake && controller.decision.endsAt != nil
        if counting, ticker == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.draw() }
            }
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
        } else if !counting {
            ticker?.invalidate()
            ticker = nil
        }
        draw()
    }

    private func draw() {
        guard let button = item.button else { return }
        let awake = controller.isAwake
        let image = NSImage(systemSymbolName: awake ? "cup.and.saucer.fill" : "cup.and.saucer", accessibilityDescription: "Espresso")
        image?.isTemplate = true
        button.image = image
        if awake, let end = controller.decision.endsAt {
            button.title = " " + DurationFormat.compact(remaining(end))
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
        }
        button.toolTip = "Espresso: \(headlineText)"
        button.setAccessibilityLabel("Espresso, \(headlineText)")
        headline?.title = headlineText
    }

    /// Rounded up, so a new one-hour timer reads 1:00 rather than 0:59.
    private func remaining(_ end: Date) -> TimeInterval { end.timeIntervalSinceNow.rounded(.up) }

    private var headlineText: String {
        guard controller.isAwake else { return "Off" }
        guard let end = controller.decision.endsAt else { return "Active" }
        return "Active: \(DurationFormat.full(remaining(end))) left"
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menu.removeAllItems()
        let decision = controller.decision
        let sleep = controller.settings.sleep

        headline = add(menu, headlineText, #selector(toggle), on: controller.isAwake)
        let notes = [decision.blocked?.reason ?? controller.problem].compactMap { $0 }
            + decision.triggers.map { "Because: \($0.reason)" }
            + decision.paused.map { "Paused: \($0.reason)" }
        for note in notes { add(menu, note, nil).indentationLevel = 1 }

        menu.addItem(.separator())
        let durations = submenu(menu, "Keep awake for")
        for seconds in DurationFormat.presets {
            add(durations, DurationFormat.label(seconds), #selector(startPreset(_:))).representedObject = seconds
        }
        add(durations, "Custom…", #selector(startCustom))
        durations.addItem(.separator())
        add(durations, "Until I turn it off", #selector(startIndefinite))
        add(menu, "Keep awake until…", #selector(startUntil))
        fillWatched(submenu(menu, "While app is running"))

        menu.addItem(.separator())
        let options = submenu(menu, "Sleep options")
        add(options, "Prevent display sleep", #selector(toggleDisplay), on: sleep.display)
        add(options, "Prevent system idle sleep", #selector(toggleIdle), on: sleep.idle)
        add(options, "Prevent disk idle sleep", #selector(toggleDisk), on: sleep.disk)
        let system = add(options, "Prevent system sleep (on AC power)", #selector(toggleSystem), on: sleep.effective.system)
        if sleep.lidClosed {
            system.isEnabled = false
            system.toolTip = "Needed by “Stay awake with lid closed”."
        }
        options.addItem(.separator())
        add(options, "Stay awake with lid closed (on AC power)", #selector(toggleLid), on: sleep.lidClosed)

        menu.addItem(.separator())
        add(menu, "Start at login", #selector(toggleLogin), on: LoginItem.isEnabled)
        add(menu, "Settings…", #selector(openSettings), key: ",")
        add(menu, "About Espresso", #selector(about))
        add(menu, "Quit Espresso", #selector(quit), key: "q")
    }

    private func fillWatched(_ menu: NSMenu) {
        let watched = controller.settings.watched
        let candidates = RunningApps.list().filter { app in !watched.contains { $0.kind == .app && $0.id == app.item.id } }
        for item in watched {
            let entry = add(menu, item.name, #selector(toggleWatched(_:)), on: true)
            entry.representedObject = item
            entry.image = RunningApps.icon(for: item)
        }
        if !watched.isEmpty, !candidates.isEmpty { menu.addItem(.separator()) }
        for app in candidates {
            let entry = add(menu, app.item.name, #selector(toggleWatched(_:)))
            entry.representedObject = app.item
            entry.image = app.icon
        }
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?, on: Bool = false, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = on ? .on : .off
        item.isEnabled = action != nil
        menu.addItem(item)
        return item
    }

    private func submenu(_ menu: NSMenu, _ title: String) -> NSMenu {
        let child = NSMenu()
        child.autoenablesItems = false
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.submenu = child
        menu.addItem(parent)
        return child
    }

    // MARK: - Actions

    @objc private func toggle() { controller.toggle() }
    @objc private func startPreset(_ sender: NSMenuItem) {
        if let seconds = sender.representedObject as? TimeInterval { controller.turnOn(until: Date().addingTimeInterval(seconds)) }
    }
    @objc private func startCustom() {
        if let seconds = Dialogs.askDuration() { controller.turnOn(until: Date().addingTimeInterval(seconds)) }
    }
    @objc private func startUntil() { if let end = Dialogs.askTime() { controller.turnOn(until: end) } }
    @objc private func startIndefinite() { controller.turnOn(until: nil) }
    @objc private func toggleWatched(_ sender: NSMenuItem) {
        if let item = sender.representedObject as? WatchedItem { controller.toggleWatched(item) }
    }
    @objc private func toggleDisplay() { controller.update { $0.sleep.display.toggle() } }
    @objc private func toggleIdle() { controller.update { $0.sleep.idle.toggle() } }
    @objc private func toggleDisk() { controller.update { $0.sleep.disk.toggle() } }
    @objc private func toggleSystem() { controller.update { $0.sleep.system.toggle() } }
    @objc private func toggleLid() { controller.update { $0.sleep.lidClosed.toggle() } }
    @objc private func toggleLogin() {
        if let message = LoginItem.set(!LoginItem.isEnabled) { Dialogs.warn("Start at login", message) }
    }
    @objc private func openSettings() { SettingsWindow.show(controller) }
    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
