import XCTest
@testable import LoadGlow

final class AITests: XCTestCase {
    func testClaudeUsage() {
        let output = """
        Current session: 3% used · resets Dec 24 at 2pm (Asia/Seoul)
        Current week (all models): 73% used · day 7 of 7 · resets Dec 24 at 12pm (Asia/Seoul)
        Current week (Fable): 82% used · resets Dec 24 at 12pm (Asia/Seoul)
        """
        XCTAssertEqual(claudeUsage(in: output), Usage(fiveHours: 0.03, week: 0.73))
        // As printed for a plan without a five-hour limit.
        XCTAssertEqual(claudeUsage(in: "Current week (all models): 22% used · day 6 of 7"), Usage(fiveHours: nil, week: 0.22))
        XCTAssertNil(claudeUsage(in: "Please run /login"))
    }

    func testShownLimitIsTheChosenOneIfThePlanHasIt() {
        let both = Usage(fiveHours: 0.1, week: 0.2)
        XCTAssertEqual(both.shown(for: .fiveHours), .fiveHours)
        XCTAssertEqual(both.shown(for: .week), .week)
        XCTAssertEqual(Usage(week: 0.2).shown(for: .fiveHours), .week)
        XCTAssertEqual(Usage(fiveHours: 0.1).shown(for: .week), .fiveHours)
    }

    func testRetriesSlowDown() {
        // Just under whole minutes, because the account is checked once a minute.
        XCTAssertEqual([1, 2, 3, 4, 5, 50].map(retryDelay), [55, 115, 235, 475, 895, 895])
    }

    func testLoginCommandSurvivesTheShell() throws {
        // The shell must hand over the folder unchanged, or the login would land somewhere the app does not look.
        let home = "/tmp/It's a \"$HOME\" folder"
        let shell = Process(), output = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
        shell.arguments = ["-fc", AI.claude.loginCommand(executable: "/usr/bin/printenv", home: home)
            .replacingOccurrences(of: "auth login", with: "CLAUDE_CONFIG_DIR")]
        shell.standardOutput = output
        try shell.run()
        XCTAssertEqual(String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self), home + "\n")
    }

    func testConnectionComesFromLoginStatus() {
        XCTAssertEqual(AIAccount.login(of: .claude, from: #"{"loggedIn":true,"email":"a@b.c"}"#).0, .connected)
        XCTAssertEqual(AIAccount.login(of: .claude, from: #"{"loggedIn":false}"#).0, .disconnected)
        XCTAssertEqual(AIAccount.login(of: .claude, from: "unknown command").0, .unknown)
        XCTAssertEqual(AIAccount.login(of: .claude, from: nil).0, .unknown)
        XCTAssertEqual(AIAccount.login(of: .codex, from: #"{"id":2,"result":{"account":null,"requiresOpenaiAuth":true}}"#).0, .disconnected)
        XCTAssertEqual(AIAccount.login(of: .codex, from: #"{"id":2,"result":{"account":{"type":"chatgpt","email":"a@b.c"},"requiresOpenaiAuth":true}}"#).0, .connected)
        XCTAssertEqual(AIAccount.login(of: .codex, from: #"{"id":2,"error":{"code":-32600,"message":"x"}}"#).0, .unknown)
    }

    func testEmailComesFromLoginStatus() {
        XCTAssertEqual(AIAccount.login(of: .claude, from: #"{"loggedIn":true,"email":"a@b.c"}"#).email, "a@b.c")
        XCTAssertEqual(AIAccount.login(of: .codex, from: #"{"id":2,"result":{"account":{"type":"chatgpt","email":"a@b.c"},"requiresOpenaiAuth":true}}"#).email, "a@b.c")
        // An API key login has no email, but is still a connection.
        let key = AIAccount.login(of: .codex, from: #"{"id":2,"result":{"account":{"type":"apiKey"},"requiresOpenaiAuth":true}}"#)
        XCTAssertEqual(key.0, .connected)
        XCTAssertNil(key.email)
    }

    func testCodexUsageTellsLimitsApartByLength() {
        let five = #"{"usedPercent":90,"windowDurationMins":300,"resetsAt":1}"#, week = #"{"usedPercent":33,"windowDurationMins":10080,"resetsAt":2}"#
        func answer(_ first: String, _ second: String) -> String {
            #"{"id":2,"result":{"rateLimits":{"primary":\#(first),"secondary":\#(second)}}}"#
        }
        XCTAssertEqual(codexUsage(in: answer(five, week)), Usage(fiveHours: 0.9, week: 0.33))
        XCTAssertEqual(codexUsage(in: answer(week, "null")), Usage(fiveHours: nil, week: 0.33))
        XCTAssertEqual(codexUsage(in: answer(five, "null")), Usage(fiveHours: 0.9, week: nil))
        // The free plan, as answered by codex 0.180.0.
        XCTAssertEqual(codexUsage(in: answer(#"{"usedPercent":0,"windowDurationMins":43200,"resetsAt":1801117848}"#, "null")), Usage(fiveHours: nil, week: 0, weekName: "30d"))
        XCTAssertNil(codexUsage(in: #"{"id":2,"error":{"code":-32600,"message":"x"}}"#))
    }

    private func line(_ id: String, output: Int, at: String = "2026-12-29T06:00:00.000Z") -> String {
        #"{"type":"assistant","timestamp":"\#(at)","cwd":"/Users/me/Looper","message":{"id":"\#(id)","usage":{"input_tokens":1,"output_tokens":\#(output),"cache_creation_input_tokens":10,"cache_read_input_tokens":9999}}}"# + "\n"
    }

    func testRepeatedLinesCountOnceAndCacheReadsAreLeftOut() {
        var log = SessionLog(.claude)
        log.add(Data((line("a", output: 100) + line("a", output: 100) + line("b", output: 5)).utf8))
        XCTAssertEqual(log.tokens, 111 + 16)
        XCTAssertEqual(log.project, "Looper")
        XCTAssertFalse(log.isUnreadable)
    }

    func testLineSplitAcrossReads() {
        let data = Data(line("a", output: 100).utf8)
        var log = SessionLog(.claude)
        log.add(data.prefix(50))
        XCTAssertEqual(log.tokens, 0)
        log.add(data.dropFirst(50))
        XCTAssertEqual(log.tokens, 111)
    }

    func testTokensSince() {
        var log = SessionLog(.claude)
        log.add(Data((line("a", output: 100) + line("b", output: 5, at: "2026-12-29T06:05:00.000Z")).utf8))
        XCTAssertEqual(log.tokens(since: ISO8601DateFormatter().date(from: "2026-12-29T06:04:00Z")!), 16)
    }

    func testChangedFormatIsReportedInsteadOfCountedAsZero() {
        var log = SessionLog(.claude)
        log.add(Data(#"{"type":"assistant","message":{"usage":{"tokens":5}}}"#.utf8 + [10]))
        XCTAssertTrue(log.isUnreadable)
    }

    func testUpdateReadsOnlyNewBytesAndRestartsWhenTheFileShrinks() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        var log = SessionLog(.claude)
        try Data((line("a", output: 100) + line("b", output: 100)).utf8).write(to: file)
        log.update(from: file)
        log.update(from: file)
        XCTAssertEqual(log.tokens, 222)
        try Data(line("c", output: 5).utf8).write(to: file)
        log.update(from: file)
        XCTAssertEqual(log.tokens, 16)
    }

    func testCodexTokens() {
        func count(_ total: Int, input: Int, cached: Int, output: Int) -> String {
            #"{"timestamp":"2026-12-29T06:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1,"cached_input_tokens":0,"output_tokens":1,"reasoning_output_tokens":0,"total_tokens":\#(total)},"last_token_usage":{"input_tokens":\#(input),"cached_input_tokens":\#(cached),"output_tokens":\#(output),"reasoning_output_tokens":3,"total_tokens":9}},"rate_limits":null}}"# + "\n"
        }
        let start = #"{"timestamp":"2026-12-29T06:00:00.000Z","type":"session_meta","payload":{"id":"x","cwd":"/Users/me/Looper"}}"# + "\n"
        let limitsOnly = #"{"timestamp":"2026-12-29T06:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":null}}"# + "\n"
        var log = SessionLog(.codex)
        log.add(Data((start + limitsOnly + count(500, input: 400, cached: 300, output: 50)
            + count(500, input: 400, cached: 300, output: 50) + count(900, input: 390, cached: 390, output: 10)).utf8))
        XCTAssertEqual(log.tokens, 150 + 10)
        XCTAssertEqual(log.project, "Looper")
        XCTAssertFalse(log.isUnreadable)
    }

    func testShortTokens() {
        XCTAssertEqual([0, 950, 4140, 31_700, 501_000, 1_234_567].map(shortTokens), ["0", "950", "4.14k", "31.7k", "501k", "1.23m"])
    }

    func testTokenActivityScale() {
        XCTAssertEqual(tokenActivity(perMinute: 0), 0)
        XCTAssertEqual(tokenActivity(perMinute: 500), 0)
        XCTAssertEqual(tokenActivity(perMinute: 5000), 0.5, accuracy: 0.0001)
        XCTAssertEqual(tokenActivity(perMinute: 50000), 1, accuracy: 0.0001)
        XCTAssertEqual(tokenActivity(perMinute: 900_000), 1)
    }

    func testAnyUseLightsAToken() {
        XCTAssertEqual([0, 0.01, 0.25, 0.26, 0.75, 1, 2].map(TokenStack.lit), [0, 1, 1, 2, 3, 4, 4])
        XCTAssertEqual(TokenStack.litHeight(at: 0), 0)
        XCTAssertGreaterThan(TokenStack.litHeight(at: 1), 0.93)
    }
}
