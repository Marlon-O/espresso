/// Decides what to do with the kernel's "ignore the lid" switch.
///
/// There is one switch for the whole system and nothing reports its state.
/// macOS's power manager (powerd) turns it on while a monitor is attached on AC
/// power, and resets it to suit itself whenever displays or power change.
public enum LidSwitch {
    public enum Action: Equatable, Sendable { case set, clear, leave }

    public static func action(wanted: Bool, isSet: Bool, systemNeedsIt: Bool) -> Action {
        // Set it even if already set, because powerd may have reset it since.
        if wanted { return .set }
        // Clearing it while powerd needs it would put a closed Mac with a
        // monitor to sleep. powerd clears it itself when that ends.
        return isSet && !systemNeedsIt ? .clear : .leave
    }
}
