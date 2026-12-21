import Foundation
import IOKit.pwr_mgt

/// Stops a closed lid from putting the Mac to sleep, without admin rights, via
/// the kPMSetClamshellSleepState call declared in IOPMLibDefs.h.
///
/// The override lives in the kernel and outlasts this process, so it must be
/// cleared on every way out. A saved marker lets the next launch clear one left
/// by a crash, without disturbing an override some other app has set.
@MainActor
final class LidSleepControl {
    private static let marker = "lidOverrideSet"
    private(set) var isOverridden = false

    func clearLeftover() {
        guard UserDefaults.standard.bool(forKey: Self.marker) else { return }
        isOverridden = true
        _ = set(false)
    }

    func set(_ override: Bool) -> kern_return_t {
        guard override != isOverridden else { return KERN_SUCCESS }
        if override {
            UserDefaults.standard.set(true, forKey: Self.marker)
            CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
        }
        let result = send(override)
        if result == KERN_SUCCESS { isOverridden = override }
        if !isOverridden {
            UserDefaults.standard.removeObject(forKey: Self.marker)
            CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
        }
        return result
    }

    private func send(_ override: Bool) -> kern_return_t {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return KERN_FAILURE }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        let opened = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard opened == KERN_SUCCESS else { return opened }
        defer { IOServiceClose(connection) }
        var input: UInt64 = override ? 1 : 0
        var outputs: UInt32 = 0
        return IOConnectCallScalarMethod(connection, UInt32(kPMSetClamshellSleepState), &input, 1, nil, &outputs)
    }
}
