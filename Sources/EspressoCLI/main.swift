import Darwin
import EspressoCore
import Foundation

let usage = """
Usage: espresso <command>

  on [duration]        Keep the Mac awake: on, on 45m, on 2h, on 1h30m
  on until <time>      Keep it awake until a time: on until 18:00, on until 6pm
  on forever           Keep it awake until turned off, ignoring the default duration
  off                  Let the Mac sleep; active rules pause until they next start
  toggle               Switch between on and off
  status [--json]      Show whether the Mac is being kept awake, and why
  run -- <command>     Keep the Mac awake for as long as a command runs
"""

func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data("espresso: \(message)\n".utf8))
    exit(code)
}

/// The app this command ships inside, following the link it was run through.
func bundledApp() -> URL? {
    guard let path = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
    let app = path.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return app.pathExtension == "app" ? app : nil
}

func connectLaunchingIfNeeded() -> Int32? {
    let path = AppPaths.socket.path
    if let fd = UnixSocket.connect(to: path) { return fd }
    guard let app = bundledApp() else { return nil }
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", app.path]
    guard (try? open.run()) != nil else { return nil }
    for _ in 0..<50 {
        usleep(100_000)
        if let fd = UnixSocket.connect(to: path) { return fd }
    }
    return nil
}

func exchange(_ request: Request, on fd: Int32) -> Reply? {
    guard let data = try? Wire.encode(request), UnixSocket.write(data, to: fd),
          let line = UnixSocket.readLine(from: fd) else { return nil }
    return try? Wire.decode(Reply.self, from: line)
}

func describe(_ status: StatusReport) -> String {
    var lines: [String] = []
    if status.awake {
        if let end = status.endsAt {
            let left = DurationFormat.full(end.timeIntervalSinceNow.rounded(.up))
            lines.append("On, \(left) left (until \(end.formatted(date: .omitted, time: .shortened)))")
        } else {
            lines.append("On")
        }
    } else {
        lines.append("Off")
    }
    if let blocked = status.blocked { lines.append("  \(blocked)") }
    lines += status.reasons.map { "  Because: \($0)" }
    lines += status.paused.map { "  Paused: \($0)" }
    if status.lidProtected { lines.append("  Stays awake with the lid closed") }
    return lines.joined(separator: "\n")
}

func printJSON(_ status: StatusReport?) {
    struct Output: Encodable {
        let running: Bool
        let status: StatusReport?
    }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? encoder.encode(Output(running: status != nil, status: status)) {
        print(String(decoding: data, as: UTF8.self))
    }
}

func showStatus(json: Bool) -> Never {
    let status = UnixSocket.connect(to: AppPaths.socket.path).flatMap { exchange(Request(.status), on: $0)?.status }
    if json {
        printJSON(status)
    } else {
        print(status.map(describe) ?? "Off (Espresso isn't running)")
    }
    exit(0)
}

func send(_ request: Request) -> Never {
    if request.action == .off {
        guard let fd = UnixSocket.connect(to: AppPaths.socket.path) else {
            print("Off (Espresso isn't running)")
            exit(0)
        }
        finish(exchange(request, on: fd))
    }
    guard let fd = connectLaunchingIfNeeded() else { fail("couldn't start or reach the Espresso app.") }
    finish(exchange(request, on: fd))
}

func finish(_ reply: Reply?) -> Never {
    guard let reply else { fail("the Espresso app didn't answer.") }
    if !reply.ok { fail(reply.error ?? "the request failed.") }
    if let status = reply.status { print(describe(status)) }
    exit(0)
}

// Set before any forwarding handler is installed.
nonisolated(unsafe) var childPID: pid_t = 0

/// The hold lasts as long as the connection, so it is released however this
/// process ends.
func run(_ command: [String]) -> Never {
    let label = ([(command[0] as NSString).lastPathComponent] + command.dropFirst()).joined(separator: " ")
    let shortLabel = label.count > 40 ? label.prefix(39) + "…" : label
    let warn = { (text: String) in FileHandle.standardError.write(Data("espresso: \(text)\n".utf8)) }
    if let fd = connectLaunchingIfNeeded(), let reply = exchange(Request(.hold, label: shortLabel), on: fd) {
        if let blocked = reply.status?.blocked { warn("the Mac may still sleep. \(blocked).") }
    } else {
        warn("couldn't reach the Espresso app, so the Mac may sleep while this runs.")
    }

    // Ctrl-C reaches the child directly because it shares the terminal. This
    // process ignores it, so it can wait and pass on the child's exit code.
    signal(SIGINT, SIG_IGN)
    signal(SIGQUIT, SIG_IGN)

    var attributes: posix_spawnattr_t?
    posix_spawnattr_init(&attributes)
    var defaults = sigset_t()
    sigemptyset(&defaults)
    sigaddset(&defaults, SIGINT)
    sigaddset(&defaults, SIGQUIT)
    posix_spawnattr_setsigdefault(&attributes, &defaults)
    posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSIGDEF))
    var arguments: [UnsafeMutablePointer<CChar>?] = command.map { strdup($0) } + [nil]
    var pid: pid_t = 0
    let result = posix_spawnp(&pid, command[0], nil, &attributes, &arguments, environ)
    guard result == 0 else {
        fail("\(command[0]): \(String(cString: strerror(result)))", code: result == ENOENT ? 127 : 126)
    }
    childPID = pid
    for number in [SIGTERM, SIGHUP] { signal(number) { kill(childPID, $0) } }

    var status: Int32 = 0
    while waitpid(pid, &status, 0) < 0 && errno == EINTR {}
    let signalNumber = status & 0x7F
    exit(signalNumber == 0 ? (status >> 8) & 0xFF : 128 + signalNumber)
}

do {
    switch try CLICommand.parse(Array(CommandLine.arguments.dropFirst())) {
    case .help: print(usage)
    case .version: print("espresso \(espressoVersion)")
    case .status(let json): showStatus(json: json)
    case .send(let request): send(request)
    case .run(let command): run(command)
    }
} catch let error as CLIError {
    fail("\(error.message)\nRun “espresso help” to see the commands.", code: 64)
}
