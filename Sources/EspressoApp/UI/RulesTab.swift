import AppKit
import EspressoCore
import SwiftUI
import UniformTypeIdentifiers

struct RulesTab: View {
    @ObservedObject var controller: AppController
    @State private var command = ""

    var body: some View {
        Form {
            Section {
                ForEach(controller.settings.watched, id: \.self) { item in
                    HStack {
                        if let icon = RunningApps.icon(for: item) { Image(nsImage: icon) }
                        Text(item.name)
                        Spacer()
                        Button { controller.toggleWatched(item) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(item.name)")
                    }
                }
                HStack {
                    TextField("Command", text: $command, prompt: Text("Command name, such as ffmpeg"))
                        .labelsHidden()
                        .onSubmit(addCommand)
                    Button("Add", action: addCommand).disabled(commandName.isEmpty)
                }
                Button("Choose App…", action: chooseApp)
            } header: {
                Text("Stay awake while these are running")
            }
            Section("Power") {
                Toggle("Stay awake while plugged in", isOn: controller.binding(\.onCharger))
                Toggle("Turn off when the battery is low", isOn: controller.binding(\.batteryFloorEnabled))
                if controller.settings.batteryFloorEnabled {
                    Stepper("At or below \(controller.settings.batteryFloorPercent)%",
                            value: controller.binding(\.batteryFloorPercent), in: AppSettings.floorRange, step: 5)
                }
            }
            Section("Schedule") {
                Toggle("Stay awake during set hours", isOn: controller.binding(\.schedule.enabled))
                if controller.settings.schedule.enabled {
                    HStack {
                        ForEach(weekdays, id: \.self) { day in
                            Toggle(Calendar.current.shortWeekdaySymbols[day - 1], isOn: dayBinding(day))
                                .toggleStyle(.button)
                                .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                        }
                    }
                    DatePicker("From", selection: time(\.schedule.startMinute), displayedComponents: .hourAndMinute)
                    DatePicker("To", selection: time(\.schedule.endMinute), displayedComponents: .hourAndMinute)
                    if let note = scheduleNote { Text(note).font(.callout).foregroundStyle(.secondary) }
                }
            }
        }
    }

    // MARK: - Watched items

    /// Accepts a path too, but only the final name is matched.
    private var commandName: String {
        (command.trimmingCharacters(in: .whitespaces) as NSString).lastPathComponent
    }

    private func addCommand() {
        let item = WatchedItem(kind: .command, id: commandName, name: commandName)
        guard !commandName.isEmpty else { return }
        if !controller.settings.watched.contains(item) { controller.toggleWatched(item) }
        command = ""
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier else {
            Dialogs.warn("Couldn't add that app", "It has no bundle identifier, so Espresso can't recognise it when it runs.")
            return
        }
        guard !controller.settings.watched.contains(where: { $0.kind == .app && $0.id == id }) else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        controller.toggleWatched(WatchedItem(kind: .app, id: id, name: name))
    }

    // MARK: - Schedule

    /// In the order the user's region starts its week.
    private var weekdays: [Int] { (0..<7).map { ($0 + Calendar.current.firstWeekday - 1) % 7 + 1 } }

    private func dayBinding(_ day: Int) -> Binding<Bool> {
        Binding(get: { controller.settings.schedule.weekdays.contains(day) }, set: { on in
            controller.update { if on { $0.schedule.weekdays.insert(day) } else { $0.schedule.weekdays.remove(day) } }
        })
    }

    private func time(_ path: WritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        Binding(get: {
            let minute = controller.settings[keyPath: path]
            return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            controller.update { $0[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) }
        })
    }

    private var scheduleNote: String? {
        let schedule = controller.settings.schedule
        if schedule.weekdays.isEmpty { return "Choose at least one day." }
        if schedule.startMinute == schedule.endMinute { return "Runs for a full 24 hours from the start time." }
        return schedule.endMinute < schedule.startMinute ? "Ends the next day." : nil
    }
}
