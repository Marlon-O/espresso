import Foundation
import Testing
@testable import EspressoCore

@Suite struct EngineTests {
    let claude = WatchedItem(kind: .command, id: "claude", name: "claude")
    let xcode = WatchedItem(kind: .app, id: "com.apple.dt.Xcode", name: "Xcode")
    let now = at(21, 12)
    let plugged = SystemSnapshot(onAC: true, batteryPercent: 80, running: [])
    func battery(_ p: Int, running: Set<WatchedItem> = []) -> SystemSnapshot {
        SystemSnapshot(onAC: false, batteryPercent: p, running: running)
    }
    func eval(_ e: inout AwakeEngine, _ s: AppSettings, _ sys: SystemSnapshot, _ t: Date? = nil) -> Decision {
        e.evaluate(settings: s, system: sys, now: t ?? now, calendar: utc)
    }

    @Test func startsOff() {
        var e = AwakeEngine()
        #expect(!eval(&e, AppSettings(), plugged).isAwake)
    }

    @Test func manualSessionWithoutEnd() {
        var e = AwakeEngine()
        e.turnOn(until: nil)
        let d = eval(&e, AppSettings(), plugged)
        #expect(d.isAwake && d.isManual && d.endsAt == nil && d.triggers.isEmpty)
        #expect(eval(&e, AppSettings(), plugged, now + 1e8).isAwake)
    }

    @Test func timerExpiresEvenIfTheMacSleptThroughIt() {
        var e = AwakeEngine()
        e.turnOn(until: now + 60)
        #expect(eval(&e, AppSettings(), plugged, now + 59).endsAt == now + 60)
        #expect(!eval(&e, AppSettings(), plugged, now + 9000).isAwake)
        #expect(!eval(&e, AppSettings(), plugged, now + 30).isAwake) // it stays ended
    }

    @Test func eachRuleKeepsAwake() {
        var s = AppSettings()
        s.watched = [claude, xcode]
        var e = AwakeEngine()
        #expect(eval(&e, s, SystemSnapshot(onAC: true, batteryPercent: 80, running: [claude])).triggers == [.watched(claude)])
        s = AppSettings(); s.onCharger = true
        #expect(eval(&e, s, plugged).triggers == [.charger])
        #expect(!eval(&e, s, battery(80)).isAwake)
        s = AppSettings()
        s.schedule = Schedule(enabled: true, weekdays: [2], startMinute: 540, endMinute: 1080)
        #expect(eval(&e, s, plugged).triggers == [.schedule])
        #expect(!eval(&e, s, plugged, at(21, 19)).isAwake)
    }

    @Test func runningItemsNotInSettingsAreIgnored() {
        var e = AwakeEngine()
        #expect(!eval(&e, AppSettings(), battery(80, running: [claude])).isAwake)
    }

    @Test func holdLastsUntilReleased() {
        var e = AwakeEngine()
        let hold = Hold(label: "make")
        e.add(hold)
        #expect(eval(&e, AppSettings(), plugged).triggers == [.hold(hold)])
        e.removeHold(id: hold.id)
        #expect(!eval(&e, AppSettings(), plugged).isAwake)
    }

    @Test func turningOffPausesOnlyCurrentRules() {
        var s = AppSettings(); s.watched = [claude, xcode]
        var e = AwakeEngine()
        let one = battery(80, running: [claude]), both = battery(80, running: [claude, xcode])
        #expect(eval(&e, s, one).isAwake)
        e.turnOff(settings: s, system: one, now: now, calendar: utc)
        let off = eval(&e, s, one)
        #expect(!off.isAwake && off.paused == [.watched(claude)])
        #expect(eval(&e, s, both).triggers == [.watched(xcode)]) // a new trigger still works
    }

    @Test func pausedRuleResumesAfterItEndsAndRestarts() {
        var s = AppSettings(); s.watched = [claude]
        var e = AwakeEngine()
        let running = battery(80, running: [claude])
        e.turnOff(settings: s, system: running, now: now, calendar: utc)
        #expect(!eval(&e, s, running).isAwake)
        #expect(!eval(&e, s, battery(80)).isAwake)
        #expect(eval(&e, s, running).isAwake)
    }

    @Test func turningOnClearsPauses() {
        var s = AppSettings(); s.watched = [claude]
        var e = AwakeEngine()
        let running = battery(80, running: [claude])
        e.turnOff(settings: s, system: running, now: now, calendar: utc)
        e.turnOn(until: now + 60)
        let d = eval(&e, s, running)
        #expect(d.isManual && d.triggers == [.watched(claude)] && d.paused.isEmpty)
    }

    @Test func ruleOutlastsTimer() {
        var s = AppSettings(); s.watched = [claude]
        var e = AwakeEngine()
        e.turnOn(until: now + 60)
        let d = eval(&e, s, battery(80, running: [claude]), now + 61)
        #expect(d.isAwake && !d.isManual && d.endsAt == nil)
    }

    @Test func batteryFloorBeatsEverything() {
        var s = AppSettings()
        s.batteryFloorEnabled = true
        s.batteryFloorPercent = 20
        s.watched = [claude]
        s.schedule = Schedule(enabled: true, weekdays: [2], startMinute: 0, endMinute: 0)
        var e = AwakeEngine()
        e.turnOn(until: nil)
        e.add(Hold(label: "make"))
        #expect(eval(&e, s, battery(21, running: [claude])).isAwake)
        let d = eval(&e, s, battery(20, running: [claude]))
        #expect(!d.isAwake && d.blocked == .batteryFloor(percent: 20) && d.triggers.isEmpty)
        // Charging brings the rules back, but not the manual session.
        let back = eval(&e, s, SystemSnapshot(onAC: true, batteryPercent: 20, running: [claude]))
        #expect(back.isAwake && !back.isManual && back.triggers.count == 3)
    }

    @Test func floorIgnoredWhenDisabledOrNoBattery() {
        var s = AppSettings()
        var e = AwakeEngine()
        e.turnOn(until: nil)
        #expect(eval(&e, s, battery(1)).isAwake)
        s.batteryFloorEnabled = true
        #expect(eval(&e, s, SystemSnapshot(onAC: true, batteryPercent: nil, running: [])).isAwake)
    }

    @Test func nothingSelectedMeansOff() {
        var s = AppSettings()
        s.sleep = SleepOptions(display: false, idle: false, disk: false, system: false, lidClosed: false)
        var e = AwakeEngine()
        e.turnOn(until: nil)
        let d = eval(&e, s, plugged)
        #expect(!d.isAwake && d.blocked == .noSleepOptions)
    }

    @Test func lidOverrideNeedsAwakeAndPower() {
        var s = AppSettings()
        s.sleep = SleepOptions(display: false, idle: true, disk: false, system: false, lidClosed: true)
        var e = AwakeEngine()
        #expect(!eval(&e, s, plugged).overrideLidSleep)
        e.turnOn(until: nil)
        let ac = eval(&e, s, plugged)
        #expect(ac.overrideLidSleep && ac.options.system && ac.options.idle && !ac.options.display)
        #expect(!eval(&e, s, battery(80)).overrideLidSleep)
    }

    @Test func nextCheckIsEarliestOfTimerAndSchedule() {
        var s = AppSettings()
        s.schedule = Schedule(enabled: true, weekdays: [2], startMinute: 780, endMinute: 840)
        var e = AwakeEngine()
        #expect(eval(&e, s, plugged).nextCheck == at(21, 13))
        e.turnOn(until: at(21, 12, 30))
        #expect(eval(&e, s, plugged).nextCheck == at(21, 12, 30))
    }
}
