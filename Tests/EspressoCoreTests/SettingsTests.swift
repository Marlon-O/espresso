import Foundation
import Testing
@testable import EspressoCore

@Suite struct SettingsTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("espresso-tests-\(UUID().uuidString)")
    var file: URL { dir.appendingPathComponent("settings.json") }

    @Test func defaultsMatchTheOriginalApp() {
        let s = AppSettings()
        #expect(s.sleep == SleepOptions(display: true, idle: true, disk: true, system: true, lidClosed: false))
        #expect(s.defaultDuration == nil)
        #expect(s.watched.isEmpty && !s.batteryFloorEnabled && !s.onCharger && !s.schedule.enabled && s.hotKey == nil)
    }

    @Test func roundTrip() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var s = AppSettings()
        s.sleep.disk = false
        s.sleep.lidClosed = true
        s.defaultDuration = 1800
        s.watched = [WatchedItem(kind: .command, id: "ffmpeg", name: "ffmpeg")]
        s.hotKey = HotKeySpec(keyCode: 14, modifiers: 768, label: "⇧⌘E")
        try SettingsStore(file: file).save(s)
        #expect(SettingsStore(file: file).load() == s)
    }

    @Test func missingFileGivesDefaults() { #expect(SettingsStore(file: file).load() == AppSettings()) }

    @Test func missingKeysFallBackToDefaults() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(#"{"onCharger":true,"sleep":{"display":false}}"#.utf8).write(to: file)
        let s = SettingsStore(file: file).load()
        #expect(s.onCharger && !s.sleep.display && s.sleep.idle && s.batteryFloorPercent == 20)
    }

    @Test func corruptFileIsSetAside() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{oops".utf8).write(to: file)
        #expect(SettingsStore(file: file).load() == AppSettings())
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(names.count == 1 && names[0].hasPrefix("settings.corrupt-"))
    }

    @Test func outOfRangeValuesAreClamped() throws {
        let json = #"{"batteryFloorPercent":400,"defaultDuration":-5,"schedule":{"startMinute":9999,"weekdays":[0,2,9]}}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(s.batteryFloorPercent == 95 && s.defaultDuration == nil)
        #expect(s.schedule.startMinute == 1439 && s.schedule.weekdays == [2])
    }
}
