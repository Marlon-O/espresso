import Foundation
import Testing
@testable import EspressoCore

@Suite struct CommandTests {
    func parse(_ a: String...) throws -> CLICommand { try CLICommand.parse(a, now: at(21, 12), calendar: utc) }

    @Test func parsesCommands() throws {
        #expect(try parse("on") == .send(Request(.on)))
        #expect(try parse("on", "2h") == .send(Request(.on, endsAt: at(21, 14))))
        #expect(try parse("on", "1h", "30m") == .send(Request(.on, endsAt: at(21, 13, 30))))
        #expect(try parse("on", "until", "18:00") == .send(Request(.on, endsAt: at(21, 18))))
        #expect(try parse("on", "forever") == .send(Request(.on, indefinite: true)))
        #expect(try parse("off") == .send(Request(.off)))
        #expect(try parse("toggle") == .send(Request(.toggle)))
        #expect(try parse("status") == .status(json: false))
        #expect(try parse("status", "--json") == .status(json: true))
        #expect(try parse("run", "--", "make", "-j8") == .run(["make", "-j8"]))
        #expect(try parse("run", "make", "--help") == .run(["make", "--help"]))
        #expect(try parse() == .help)
        #expect(try parse("--version") == .version)
    }

    @Test(arguments: [["on", "soon"], ["on", "until"], ["on", "until", "late"], ["off", "now"], ["run"], ["run", "--"], ["brew"], ["status", "-x"]])
    func rejectsBadInput(_ args: [String]) {
        #expect(throws: CLIError.self) { try CLICommand.parse(args, now: at(21, 12), calendar: utc) }
    }

    @Test func messagesRoundTrip() throws {
        let request = Request(.hold, label: "make -j8")
        #expect(try Wire.decode(Request.self, from: Wire.encode(request)) == request)
        #expect(try Wire.encode(request).last == 0x0A)
        let reply = Reply(ok: true, status: StatusReport(awake: true, manual: true, endsAt: at(21, 14), reasons: ["a"], paused: [], blocked: nil, onAC: true, batteryPercent: 80, lidProtected: false, version: "1"))
        #expect(try Wire.decode(Reply.self, from: Wire.encode(reply)) == reply)
    }

    @Test func processNameMatching() {
        // The installed `claude` points at a file named after its version.
        #expect(ProcessNames.names(executable: "/Users/x/.local/share/claude/versions/2.1.334", argv0: "claude") == ["2.1.334", "claude"])
        #expect(ProcessNames.names(executable: "/usr/bin/make", argv0: "-make") == ["make"])
        #expect(ProcessNames.names(executable: nil, argv0: "") == [])
    }
}
