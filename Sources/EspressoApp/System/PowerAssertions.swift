import EspressoCore
import Foundation
import IOKit.pwr_mgt

/// Holds one IOKit power assertion per selected option, like `caffeinate`.
/// macOS releases them itself if the app dies.
@MainActor
final class PowerAssertions {
    private var held: [String: IOPMAssertionID] = [:]

    /// Returns false if something was requested and macOS refused all of it.
    func apply(_ options: SleepOptions) -> Bool {
        var wanted: Set<String> = []
        if options.display { wanted.insert(kIOPMAssertionTypePreventUserIdleDisplaySleep as String) }
        if options.idle { wanted.insert(kIOPMAssertionTypePreventUserIdleSystemSleep as String) }
        if options.disk { wanted.insert(kIOPMAssertPreventDiskIdle as String) }
        if options.system { wanted.insert(kIOPMAssertionTypePreventSystemSleep as String) }

        for (type, id) in held where !wanted.contains(type) {
            IOPMAssertionRelease(id)
            held[type] = nil
        }
        for type in wanted where held[type] == nil {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "Espresso is keeping the Mac awake" as CFString, &id)
            if result == kIOReturnSuccess {
                held[type] = id
            } else {
                NSLog("Espresso: could not create %@ (0x%x)", type, result)
            }
        }
        return wanted.isEmpty || !held.isEmpty
    }

    func releaseAll() { _ = apply(SleepOptions(display: false, idle: false, disk: false, system: false)) }
}
