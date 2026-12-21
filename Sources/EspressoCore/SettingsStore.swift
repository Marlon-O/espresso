import Foundation

public struct SettingsStore: Sendable {
    public let file: URL

    public init(file: URL = AppPaths.support.appendingPathComponent("settings.json")) {
        self.file = file
    }

    /// An unreadable file is moved aside rather than overwritten.
    public func load() -> AppSettings {
        guard let data = try? Data(contentsOf: file) else { return AppSettings() }
        if let settings = try? JSONDecoder().decode(AppSettings.self, from: data) { return settings }
        let backup = file.deletingLastPathComponent()
            .appendingPathComponent("settings.corrupt-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: file, to: backup)
        return AppSettings()
    }

    public func save(_ settings: AppSettings) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: file, options: .atomic)
    }
}

public enum AppPaths {
    public static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Espresso", isDirectory: true)
    }
    public static var socket: URL { support.appendingPathComponent("espresso.sock") }
}
