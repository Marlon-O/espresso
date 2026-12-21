import Foundation

public struct Request: Codable, Equatable, Sendable {
    public enum Action: String, Codable, Sendable { case on, off, toggle, status, hold }
    public var action: Action
    public var endsAt: Date?
    /// With `.on`: ignore the default duration and stay on until turned off.
    public var indefinite: Bool
    /// With `.hold`: what is running. The hold lasts as long as the connection.
    public var label: String?

    public init(_ action: Action, endsAt: Date? = nil, indefinite: Bool = false, label: String? = nil) {
        self.action = action
        self.endsAt = endsAt
        self.indefinite = indefinite
        self.label = label
    }
}

public struct StatusReport: Codable, Equatable, Sendable {
    public var awake: Bool
    public var manual: Bool
    public var endsAt: Date?
    public var reasons: [String]
    public var paused: [String]
    public var blocked: String?
    public var onAC: Bool
    public var batteryPercent: Int?
    public var lidProtected: Bool
    public var version: String

    public init(awake: Bool, manual: Bool, endsAt: Date?, reasons: [String], paused: [String], blocked: String?,
                onAC: Bool, batteryPercent: Int?, lidProtected: Bool, version: String) {
        self.awake = awake
        self.manual = manual
        self.endsAt = endsAt
        self.reasons = reasons
        self.paused = paused
        self.blocked = blocked
        self.onAC = onAC
        self.batteryPercent = batteryPercent
        self.lidProtected = lidProtected
        self.version = version
    }
}

public struct Reply: Codable, Equatable, Sendable {
    public var ok: Bool
    public var error: String?
    public var status: StatusReport?

    public init(ok: Bool, error: String? = nil, status: StatusReport? = nil) {
        self.ok = ok
        self.error = error
        self.status = status
    }
}

/// One JSON object per line.
public enum Wire {
    public static let maximumLine = 64 * 1024

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try encoder.encode(value) + [0x0A]
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(type, from: data)
    }
}

public struct CLIError: Error, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

public enum CLICommand: Equatable, Sendable {
    case send(Request), status(json: Bool), run([String]), help, version

    public static func parse(_ args: [String], now: Date = Date(), calendar: Calendar = .current) throws -> CLICommand {
        guard let command = args.first else { return .help }
        let rest = Array(args.dropFirst())
        func simple(_ result: CLICommand) throws -> CLICommand {
            guard rest.isEmpty else { throw CLIError("“\(command)” takes no arguments.") }
            return result
        }
        switch command {
        case "on":
            if rest.isEmpty { return .send(Request(.on)) }
            if rest == ["forever"] { return .send(Request(.on, indefinite: true)) }
            if rest[0] == "until" {
                guard let time = ClockTime.parse(rest.dropFirst().joined()) else {
                    throw CLIError("Give a time such as “until 18:00” or “until 6pm”.")
                }
                return .send(Request(.on, endsAt: time.next(after: now, calendar: calendar)))
            }
            guard let seconds = DurationFormat.parse(rest.joined()) else {
                throw CLIError("“\(rest.joined(separator: " "))” isn't a duration. Try 45m, 2h or 1h30m.")
            }
            return .send(Request(.on, endsAt: now.addingTimeInterval(seconds)))
        case "off": return try simple(.send(Request(.off)))
        case "toggle": return try simple(.send(Request(.toggle)))
        case "status":
            if rest == ["--json"] { return .status(json: true) }
            return try simple(.status(json: false))
        case "run":
            let words = rest.first == "--" ? Array(rest.dropFirst()) : rest
            guard !words.isEmpty else { throw CLIError("Give a command to run, such as “espresso run -- make”.") }
            return .run(words)
        case "help", "-h", "--help": return .help
        case "version", "--version": return .version
        default: throw CLIError("Unknown command “\(command)”.")
        }
    }
}
