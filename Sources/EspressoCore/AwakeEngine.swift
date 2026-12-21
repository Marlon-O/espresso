import Foundation

/// A live `espresso run`.
public struct Hold: Hashable, Sendable {
    public let id: UUID
    public let label: String
    public init(id: UUID = UUID(), label: String) {
        self.id = id
        self.label = label
    }
}

/// Something other than the user's click that keeps the Mac awake.
public enum Trigger: Hashable, Sendable {
    case watched(WatchedItem), charger, schedule, hold(Hold)

    public var reason: String {
        switch self {
        case .watched(let item): return "\(item.name) is running"
        case .charger: return "Plugged in"
        case .schedule: return "Scheduled hours"
        case .hold(let hold): return "Running “\(hold.label)”"
        }
    }
}

public enum Block: Equatable, Sendable {
    case batteryFloor(percent: Int), noSleepOptions

    public var reason: String {
        switch self {
        case .batteryFloor(let percent): return "Battery is at or below \(percent)%"
        case .noSleepOptions: return "No sleep options are selected"
        }
    }
}

public struct SystemSnapshot: Equatable, Sendable {
    public var onAC: Bool
    /// Nil on Macs without a battery.
    public var batteryPercent: Int?
    public var running: Set<WatchedItem>

    public init(onAC: Bool, batteryPercent: Int?, running: Set<WatchedItem>) {
        self.onAC = onAC
        self.batteryPercent = batteryPercent
        self.running = running
    }
}

public struct Decision: Equatable, Sendable {
    public var isAwake = false
    public var isManual = false
    public var endsAt: Date?
    /// Rules currently keeping the Mac awake.
    public var triggers: [Trigger] = []
    /// Rules the user switched off until they next start.
    public var paused: [Trigger] = []
    public var blocked: Block?
    public var options = SleepOptions(display: false, idle: false, disk: false, system: false)
    public var overrideLidSleep = false
    /// When time alone could next change this decision.
    public var nextCheck: Date?

    public init() {}
}

/// Decides whether the Mac should be awake. It has no side effects: callers
/// supply the settings, system state and time, and act on the decision.
public struct AwakeEngine: Sendable {
    private struct Session: Sendable { var endsAt: Date? }

    private var session: Session?
    private var holds: [Hold] = []
    private var paused: Set<Trigger> = []

    public init() {}

    /// Starts a manual session. Asking for "on" also lifts any paused rules.
    public mutating func turnOn(until end: Date?) {
        session = Session(endsAt: end)
        paused = []
    }

    /// Ends the session and pauses the rules active now, so "off" stays off.
    public mutating func turnOff(settings: AppSettings, system: SystemSnapshot, now: Date, calendar: Calendar = .current) {
        session = nil
        paused.formUnion(activeTriggers(settings, system, now, calendar))
    }

    public mutating func add(_ hold: Hold) { holds.append(hold) }
    public mutating func removeHold(id: UUID) { holds.removeAll { $0.id == id } }

    public mutating func evaluate(settings: AppSettings, system: SystemSnapshot, now: Date, calendar: Calendar = .current) -> Decision {
        let active = activeTriggers(settings, system, now, calendar)
        paused.formIntersection(active) // a paused rule resumes once it has ended
        if let end = session?.endsAt, end <= now { session = nil }

        var decision = Decision()
        decision.blocked = block(settings, system)
        if decision.blocked != nil { session = nil }
        decision.paused = active.filter(paused.contains)

        if decision.blocked == nil {
            decision.triggers = active.filter { !paused.contains($0) }
            decision.isManual = session != nil
            decision.endsAt = session?.endsAt
            decision.isAwake = decision.isManual || !decision.triggers.isEmpty
        }
        if decision.isAwake {
            decision.options = settings.sleep.effective
            decision.overrideLidSleep = settings.sleep.lidClosed && system.onAC
        }
        decision.nextCheck = [decision.endsAt, settings.schedule.nextBoundary(after: now, calendar: calendar)]
            .compactMap { $0 }.min()
        return decision
    }

    private func block(_ settings: AppSettings, _ system: SystemSnapshot) -> Block? {
        if settings.batteryFloorEnabled, !system.onAC, let percent = system.batteryPercent,
           percent <= settings.batteryFloorPercent {
            return .batteryFloor(percent: settings.batteryFloorPercent)
        }
        return settings.sleep.isEmpty ? .noSleepOptions : nil
    }

    private func activeTriggers(_ settings: AppSettings, _ system: SystemSnapshot, _ now: Date, _ calendar: Calendar) -> [Trigger] {
        var active = holds.map(Trigger.hold)
        active += settings.watched.filter(system.running.contains).map(Trigger.watched)
        if settings.onCharger, system.onAC { active.append(.charger) }
        if settings.schedule.isActive(at: now, calendar: calendar) { active.append(.schedule) }
        return active
    }
}
