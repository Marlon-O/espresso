import AppKit
import Darwin
import EspressoCore

/// Reports which watched apps and commands are running.
@MainActor
final class ProcessMonitor {
    private(set) var running: Set<WatchedItem> = []
    private var watched: [WatchedItem] = []
    private var runningCommands: Set<String> = []
    private var appObservation: NSKeyValueObservation?
    private var poll: Timer?
    private var scanning = false
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        // Unlike the launch and quit notifications, this list also covers menu bar apps.
        appObservation = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            DispatchQueue.main.async { self?.update() }
        }
    }

    func watch(_ items: [WatchedItem]) {
        guard items != watched else { return }
        watched = items
        let needsPolling = items.contains { $0.kind == .command }
        if needsPolling {
            if poll == nil {
                let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.scan() }
                }
                timer.tolerance = 1
                RunLoop.main.add(timer, forMode: .common)
                poll = timer
            }
            scan()
        } else {
            poll?.invalidate()
            poll = nil
            runningCommands = []
        }
        update(notify: false)
    }

    private func scan() {
        guard !scanning else { return }
        scanning = true
        Task { [weak self] in
            let names = await Task.detached(priority: .utility) { ProcessMonitor.commandNames() }.value
            guard let self else { return }
            self.scanning = false
            self.runningCommands = names
            self.update()
        }
    }

    private func update(notify: Bool = true) {
        let apps = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let now = Set(watched.filter { $0.kind == .app ? apps.contains($0.id) : runningCommands.contains($0.id) })
        guard now != running else { return }
        running = now
        if notify { onChange() }
    }

    // MARK: - Process list

    private nonisolated static func commandNames() -> Set<String> {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard count > 0 else { return [] }
        var names: Set<String> = []
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        for pid in pids.prefix(Int(count)) where pid > 0 {
            let length = proc_pidpath(pid, &path, UInt32(path.count))
            let executable = length > 0 ? String(decoding: path.prefix(Int(length)).map(UInt8.init(bitPattern:)), as: UTF8.self) : nil
            names.formUnion(ProcessNames.names(executable: executable, argv0: argv0(of: pid)))
        }
        return names
    }

    /// Reads argv[0]. macOS only allows this for the user's own processes.
    /// Layout: argc (Int32), executable path, padding zeros, argv[0], ...
    private nonisolated static func argv0(of pid: pid_t) -> String? {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > 4 else { return nil }
        let bytes = buffer[4..<size]
        guard let pathEnd = bytes.firstIndex(of: 0),
              let start = bytes[pathEnd...].firstIndex(where: { $0 != 0 }) else { return nil }
        let end = bytes[start...].firstIndex(of: 0) ?? size
        return String(decoding: bytes[start..<end], as: UTF8.self)
    }
}
