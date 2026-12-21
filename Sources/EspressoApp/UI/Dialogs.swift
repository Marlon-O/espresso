import AppKit
import EspressoCore

@MainActor
enum Dialogs {
    static func warn(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    static func askDuration() -> TimeInterval? {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "1h 30m"
        var message = "Enter a duration such as 45m, 2h or 1h 30m. A number on its own means minutes."
        while ask("Keep awake for", message, field) {
            if let seconds = DurationFormat.parse(field.stringValue) { return seconds }
            message = "That isn't a duration Espresso understands. Try 45m, 2h or 1h 30m."
        }
        return nil
    }

    static func askTime() -> Date? {
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        picker.datePickerElements = .hourMinute
        picker.datePickerStyle = .textFieldAndStepper
        picker.dateValue = Date().addingTimeInterval(3600)
        guard ask("Keep awake until", "A time that has already passed today means tomorrow.", picker) else { return nil }
        let time = Calendar.current.dateComponents([.hour, .minute], from: picker.dateValue)
        return ClockTime(hour: time.hour ?? 0, minute: time.minute ?? 0).next(after: Date())
    }

    private static func ask(_ title: String, _ message: String, _ field: NSControl) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Keep Awake")
        alert.addButton(withTitle: "Cancel")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
