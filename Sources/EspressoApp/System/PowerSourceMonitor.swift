import Foundation
import IOKit.ps

@MainActor
final class PowerSourceMonitor {
    private(set) var onAC = true
    private(set) var batteryPercent: Int?
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let address = UInt(bitPattern: context)
            MainActor.assumeIsolated {
                let monitor = Unmanaged<PowerSourceMonitor>.fromOpaque(UnsafeRawPointer(bitPattern: address)!).takeUnretainedValue()
                monitor.changed()
            }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    private func changed() {
        let before = (onAC, batteryPercent)
        read()
        if before != (onAC, batteryPercent) { onChange() }
    }

    private func read() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return }
        if let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? {
            onAC = type == kIOPSACPowerValue
        }
        batteryPercent = nil
        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as [CFTypeRef]? ?? []
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let full = details[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            batteryPercent = Int((Double(current) / Double(full) * 100).rounded())
        }
    }
}
