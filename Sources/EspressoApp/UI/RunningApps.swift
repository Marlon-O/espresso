import AppKit
import EspressoCore

@MainActor
enum RunningApps {
    struct Entry {
        let item: WatchedItem
        let icon: NSImage?
    }

    /// Ordinary apps with a Dock icon, by name.
    static func list() -> [Entry] {
        var seen: Set<String> = []
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, let name = app.localizedName, seen.insert(id).inserted else { return nil }
                return Entry(item: WatchedItem(kind: .app, id: id, name: name), icon: small(app.icon))
            }
            .sorted { $0.item.name.localizedCaseInsensitiveCompare($1.item.name) == .orderedAscending }
    }

    static func icon(for item: WatchedItem) -> NSImage? {
        switch item.kind {
        case .command: return NSImage(systemSymbolName: "terminal", accessibilityDescription: "Command")
        case .app:
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.id) else { return nil }
            return small(NSWorkspace.shared.icon(forFile: url.path))
        }
    }

    private static func small(_ image: NSImage?) -> NSImage? {
        let copy = image?.copy() as? NSImage
        copy?.size = NSSize(width: 16, height: 16)
        return copy
    }
}
