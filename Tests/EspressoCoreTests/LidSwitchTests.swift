import Testing
@testable import EspressoCore

/// macOS's own power manager uses the same switch, so Espresso has to share it.
@Suite struct LidSwitchTests {
    @Test func setsWhenWanted() {
        #expect(LidSwitch.action(wanted: true, isSet: false, systemNeedsIt: false) == .set)
    }
    @Test func setsAgainBecauseMacOSMayHaveResetIt() {
        #expect(LidSwitch.action(wanted: true, isSet: true, systemNeedsIt: false) == .set)
        #expect(LidSwitch.action(wanted: true, isSet: true, systemNeedsIt: true) == .set)
    }
    @Test func clearsWhenNoLongerWanted() {
        #expect(LidSwitch.action(wanted: false, isSet: true, systemNeedsIt: false) == .clear)
    }
    @Test func waitsWhileMacOSNeedsItForAMonitor() {
        #expect(LidSwitch.action(wanted: false, isSet: true, systemNeedsIt: true) == .leave)
    }
    @Test func neverClearsWhatItDidNotSet() {
        #expect(LidSwitch.action(wanted: false, isSet: false, systemNeedsIt: false) == .leave)
        #expect(LidSwitch.action(wanted: false, isSet: false, systemNeedsIt: true) == .leave)
    }
}
