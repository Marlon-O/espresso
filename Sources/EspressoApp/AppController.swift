import AppKit
import EspressoCore

/// Connects what the app observes to the engine, and the engine's decision to
/// what the app does.
@MainActor
final class AppController: ObservableObject {
    @Published private(set) var settings: AppSettings
    @Published private(set) var decision = Decision()
    /// Set when macOS refuses to keep the Mac awake.
    @Published private(set) var problem: String?
    @Published private(set) var hotKeyFailed = false

    var onUpdate: () -> Void = {}
    var onBlocked: () -> Void = {}

    private let store = SettingsStore()
    private var engine = AwakeEngine()
    private let assertions = PowerAssertions()
    private let lid = LidSleepControl()
    private var lidClearFailed = false
    private var checkTimer: Timer?
    private lazy var power = PowerSourceMonitor { [weak self] in self?.refresh() }
    private lazy var processes = ProcessMonitor { [weak self] in self?.refresh() }
    private lazy var hotKey = HotKey { [weak self] in self?.toggle() }
    private lazy var server = CommandServer(
        handler: { [weak self] request, id in self?.handle(request, id) ?? Reply(ok: false, error: "Espresso is quitting.") },
        onClose: { [weak self] id in
            self?.engine.removeHold(id: id)
            self?.refresh()
        })

    init() { settings = store.load() }

    var isAwake: Bool { decision.isAwake && problem == nil }

    func start() {
        hotKeyFailed = !hotKey.register(settings.hotKey)
        do { try server.start() } catch { NSLog("Espresso: the Terminal command is unavailable: %@", "\(error)") }
        let refreshOn: [(NotificationCenter, Notification.Name)] = [
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
            (.default, .NSSystemClockDidChange), (.default, .NSSystemTimeZoneDidChange),
            (.default, NSApplication.didChangeScreenParametersNotification),
        ]
        for (center, name) in refreshOn {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        refresh()
    }

    func shutDown() {
        checkTimer?.invalidate()
        assertions.releaseAll()
        if lid.update(wanted: false, onAC: power.onAC) != KERN_SUCCESS { NSLog("Espresso: could not restore lid sleep") }
        server.stop()
    }

    // MARK: - Actions

    func toggle() {
        if isAwake { turnOff() } else { turnOn() }
    }

    /// Uses the default duration set in Settings.
    func turnOn() { turnOn(until: settings.defaultDuration.map { Date().addingTimeInterval($0) }) }

    func turnOn(until end: Date?) {
        engine.turnOn(until: end)
        refresh()
        if decision.blocked != nil { onBlocked() }
    }

    func turnOff() {
        engine.turnOff(settings: settings, system: snapshot, now: Date())
        refresh()
    }

    func update(_ change: (inout AppSettings) -> Void) {
        var new = settings
        change(&new)
        guard new != settings else { return }
        let hotKeyChanged = new.hotKey != settings.hotKey
        settings = new
        do { try store.save(new) } catch { NSLog("Espresso: could not save settings: %@", "\(error)") }
        if hotKeyChanged { hotKeyFailed = !hotKey.register(new.hotKey) }
        refresh()
    }

    func toggleWatched(_ item: WatchedItem) {
        update {
            if let index = $0.watched.firstIndex(where: { $0.kind == item.kind && $0.id == item.id }) {
                $0.watched.remove(at: index)
            } else {
                $0.watched.append(item)
            }
        }
    }

    /// While recording a new shortcut, the old one must not fire.
    func suspendHotKey(_ suspended: Bool) { hotKeyFailed = !hotKey.register(suspended ? nil : settings.hotKey) }

    // MARK: - Decision

    private var snapshot: SystemSnapshot {
        SystemSnapshot(onAC: power.onAC, batteryPercent: power.batteryPercent, running: processes.running)
    }

    func refresh() {
        processes.watch(settings.watched)
        let decision = engine.evaluate(settings: settings, system: snapshot, now: Date())
        problem = assertions.apply(decision.options) ? nil : "macOS refused to keep the Mac awake"
        self.decision = decision
        scheduleNextCheck(decision.nextCheck)
        applyLid(decision.overrideLidSleep)
        onUpdate()
    }

    private func scheduleNextCheck(_ date: Date?) {
        checkTimer?.invalidate()
        checkTimer = nil
        guard let date else { return }
        let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common) // also fires while the menu is open
        checkTimer = timer
    }

    private func applyLid(_ override: Bool) {
        let result = lid.update(wanted: override, onAC: power.onAC)
        if result == KERN_SUCCESS { lidClearFailed = false; return }
        let code = String(format: "0x%x", result)
        if override {
            // Later, so the alert doesn't run inside this update.
            DispatchQueue.main.async { [self] in
                update { $0.sleep.lidClosed = false }
                Dialogs.warn("Couldn't keep the Mac awake with the lid closed",
                             "macOS refused the change (\(code)), so Espresso turned the option off.")
            }
        } else if !lidClearFailed {
            lidClearFailed = true // warn once, but retry on every refresh
            DispatchQueue.main.async {
                Dialogs.warn("Couldn't restore normal lid sleep",
                             "macOS refused the change (\(code)). The Mac may stay awake with the lid closed until Espresso succeeds in clearing it or the Mac restarts.")
            }
        }
    }

    // MARK: - Terminal command

    private func handle(_ request: Request, _ id: UUID) -> Reply {
        switch request.action {
        case .status: break
        case .off: turnOff()
        case .on: return start(request)
        case .toggle:
            if isAwake { turnOff() } else { return start(request) }
        case .hold:
            engine.add(Hold(id: id, label: request.label ?? "command"))
            refresh()
        }
        return Reply(ok: true, status: report)
    }

    private func start(_ request: Request) -> Reply {
        let fallback = request.indefinite ? nil : settings.defaultDuration.map { Date().addingTimeInterval($0) }
        engine.turnOn(until: request.endsAt ?? fallback)
        refresh()
        let error = decision.blocked?.reason ?? problem
        return Reply(ok: error == nil, error: error, status: report)
    }

    private var report: StatusReport {
        StatusReport(awake: isAwake, manual: decision.isManual, endsAt: decision.endsAt,
                     reasons: decision.triggers.map(\.reason), paused: decision.paused.map(\.reason),
                     blocked: decision.blocked?.reason ?? problem, onAC: power.onAC,
                     batteryPercent: power.batteryPercent, lidProtected: lid.isActive, version: espressoVersion)
    }
}
