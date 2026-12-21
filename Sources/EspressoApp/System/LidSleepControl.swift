import AppKit
import EspressoCore
import IOKit.pwr_mgt

/// Stops a closed lid from putting the Mac to sleep, without admin rights, via
/// the kPMSetClamshellSleepState call declared in IOPMLibDefs.h.
///
/// The switch lives in the kernel and outlasts this process, so it must be
/// cleared on every way out. A saved marker lets the next launch clear one left
/// by a crash. It is also shared with macOS: see `LidSwitch`.
@MainActor
final class LidSleepControl {
    private static let marker = "lidOverrideSet"
    /// How long an override that macOS has reset can stay lost.
    private static let repeatInterval: TimeInterval = 2

    private(set) var isActive = false
    /// True from when Espresso sets the switch until it is safely cleared.
    private var isSet = UserDefaults.standard.bool(forKey: marker)
    private var timer: Timer?

    /// Call again whenever power or displays change: an override that couldn't
    /// be cleared yet may be clearable now.
    func update(wanted: Bool, onAC: Bool) -> kern_return_t {
        let systemNeedsIt = onAC && Self.hasExternalDisplay
        var result = KERN_SUCCESS
        switch LidSwitch.action(wanted: wanted, isSet: isSet, systemNeedsIt: systemNeedsIt) {
        case .leave: break
        case .set:
            mark(true) // first, in case of a crash straight after
            result = send(1)
            if result != KERN_SUCCESS, !isActive { mark(false) }
        case .clear:
            result = send(0)
            if result == KERN_SUCCESS { mark(false) }
        }
        isActive = wanted && result == KERN_SUCCESS
        repeatWhileActive()
        return result
    }

    private func repeatWhileActive() {
        guard isActive else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.repeatInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.send(1) }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func mark(_ set: Bool) {
        guard set != isSet else { return }
        isSet = set
        if set {
            UserDefaults.standard.set(true, forKey: Self.marker)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.marker)
        }
        CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
    }

    private static var hasExternalDisplay: Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    private func send(_ value: UInt64) -> kern_return_t {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return KERN_FAILURE }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        let opened = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard opened == KERN_SUCCESS else { return opened }
        defer { IOServiceClose(connection) }
        var input = value
        var outputs: UInt32 = 0
        return IOConnectCallScalarMethod(connection, UInt32(kPMSetClamshellSleepState), &input, 1, nil, &outputs)
    }
}
