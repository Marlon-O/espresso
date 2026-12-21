import Foundation

/// The first four mirror `caffeinate -dims`.
public struct SleepOptions: Codable, Equatable, Sendable {
    public var display: Bool
    public var idle: Bool
    public var disk: Bool
    public var system: Bool
    public var lidClosed: Bool

    public init(display: Bool = true, idle: Bool = true, disk: Bool = true, system: Bool = true, lidClosed: Bool = false) {
        self.display = display
        self.idle = idle
        self.disk = disk
        self.system = system
        self.lidClosed = lidClosed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func flag(_ key: CodingKeys, _ fallback: Bool) throws -> Bool {
            try c.decodeIfPresent(Bool.self, forKey: key) ?? fallback
        }
        self.init(display: try flag(.display, true), idle: try flag(.idle, true), disk: try flag(.disk, true),
                  system: try flag(.system, true), lidClosed: try flag(.lidClosed, false))
    }

    /// Stopping lid sleep alone isn't enough: the idle timer would still put a
    /// closed Mac to sleep, so the lid option brings the system option with it.
    public var effective: SleepOptions {
        var copy = self
        copy.system = system || lidClosed
        return copy
    }

    public var isEmpty: Bool { !(display || idle || disk || system || lidClosed) }
}

public struct WatchedItem: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case app, command }
    public var kind: Kind
    /// A bundle identifier for apps, an executable name for commands.
    public var id: String
    public var name: String

    public init(kind: Kind, id: String, name: String) {
        self.kind = kind
        self.id = id
        self.name = name
    }
}

public struct HotKeySpec: Codable, Equatable, Sendable {
    public var keyCode: UInt32
    /// Carbon modifier flags.
    public var modifiers: UInt32
    public var label: String

    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public static let floorRange = 5...95

    public var sleep = SleepOptions()
    /// How long a click on the cup lasts. Nil means until turned off.
    public var defaultDuration: TimeInterval?
    public var watched: [WatchedItem] = []
    public var batteryFloorEnabled = false
    public var batteryFloorPercent = 20
    public var onCharger = false
    public var schedule = Schedule()
    public var hotKey: HotKeySpec?

    public init() {}

    // Missing keys keep their defaults, so older files load after an update.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sleep = try c.decodeIfPresent(SleepOptions.self, forKey: .sleep) ?? sleep
        if let duration = try c.decodeIfPresent(TimeInterval.self, forKey: .defaultDuration), duration > 0 {
            defaultDuration = min(duration, DurationFormat.maximum)
        }
        watched = try c.decodeIfPresent([WatchedItem].self, forKey: .watched) ?? watched
        batteryFloorEnabled = try c.decodeIfPresent(Bool.self, forKey: .batteryFloorEnabled) ?? batteryFloorEnabled
        let percent = try c.decodeIfPresent(Int.self, forKey: .batteryFloorPercent) ?? batteryFloorPercent
        batteryFloorPercent = min(max(percent, Self.floorRange.lowerBound), Self.floorRange.upperBound)
        onCharger = try c.decodeIfPresent(Bool.self, forKey: .onCharger) ?? onCharger
        schedule = try c.decodeIfPresent(Schedule.self, forKey: .schedule) ?? schedule
        hotKey = try c.decodeIfPresent(HotKeySpec.self, forKey: .hotKey)
    }
}
