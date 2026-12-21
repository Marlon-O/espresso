import EspressoCore
import SwiftUI

struct GeneralTab: View {
    @ObservedObject var controller: AppController
    @State private var startsAtLogin = LoginItem.isEnabled
    @State private var loginMessage: String?

    private var durations: [TimeInterval] {
        let current = controller.settings.defaultDuration
        return DurationFormat.presets + (current.map { DurationFormat.presets.contains($0) ? [] : [$0] } ?? [])
    }

    var body: some View {
        Form {
            Section {
                Picker("Clicking the cup keeps the Mac awake", selection: controller.binding(\.defaultDuration)) {
                    Text("Until I turn it off").tag(TimeInterval?.none)
                    ForEach(durations, id: \.self) { Text("For \(DurationFormat.label($0))").tag(TimeInterval?.some($0)) }
                }
                Toggle("Start at login", isOn: Binding(get: { startsAtLogin }, set: { value in
                    loginMessage = LoginItem.set(value)
                    startsAtLogin = LoginItem.isEnabled
                }))
                if let loginMessage { Text(loginMessage).font(.callout).foregroundStyle(.secondary) }
            }
            Section("While awake") {
                Toggle("Prevent display sleep", isOn: controller.binding(\.sleep.display))
                Toggle("Prevent system idle sleep", isOn: controller.binding(\.sleep.idle))
                Toggle("Prevent disk idle sleep", isOn: controller.binding(\.sleep.disk))
                Toggle("Prevent system sleep (on AC power)", isOn: Binding(
                    get: { controller.settings.sleep.effective.system },
                    set: { value in controller.update { $0.sleep.system = value } }))
                    .disabled(controller.settings.sleep.lidClosed)
            }
            Section {
                Toggle("Stay awake with the lid closed", isOn: controller.binding(\.sleep.lidClosed))
            } footer: {
                Text("Only on AC power, so a MacBook in a bag still sleeps. Unplugging restores normal lid sleep.")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            startsAtLogin = LoginItem.isEnabled
        }
    }
}
