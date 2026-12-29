import AppKit

/// The limit whose usage the menu bar shows.
enum LimitChoice: String, CaseIterable {
    case fiveHours, week

    var name: String { self == .fiveHours ? localized("5h") : localized("Week") }
}

/// How much of a plan's limits is used, from 0 to 1. A limit the plan does not have is nil.
struct Usage: Equatable {
    var fiveHours: Double?
    var week: Double?
    /// Codex's free plan has one limit of 30 days, which stands in for the weekly one.
    var weekName = LimitChoice.week.name

    subscript(choice: LimitChoice) -> Double? { choice == .fiveHours ? fiveHours : week }
    func name(of choice: LimitChoice) -> String { choice == .week ? weekName : choice.name }

    /// A plan may lack the chosen limit. There is nothing to choose then, so the one it has is shown.
    func shown(for choice: LimitChoice) -> LimitChoice {
        self[choice] != nil ? choice : choice == .week ? .fiveHours : .week
    }
}

/// Seconds until the next try: about 1, 2, 4 and 8 minutes, then 15. Accounts without limits fail every time.
func retryDelay(after failures: Int) -> Double { min(60 * pow(2, Double(failures - 1)), 900) - 5 }

/// Reads "Current session: 3% used · ..." and "Current week (all models): 21% used · ...", as printed by Claude Code's
/// /usage. The session is the five-hour limit, and some plans do not have it.
func claudeUsage(in output: String) -> Usage? {
    func used(_ prefix: String) -> Double? {
        guard let line = output.split(separator: "\n").first(where: { $0.hasPrefix(prefix) }),
              let end = line.range(of: "% used") else { return nil }
        return Double(line[..<end.lowerBound].dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)).map { $0 / 100 }
    }
    let usage = Usage(fiveHours: used("Current session:"), week: used("Current week (all models):"))
    return usage == Usage() ? nil : usage
}

/// Reads Codex's account/rateLimits/read. Which limit comes first differs by plan, so they are told apart by length.
func codexUsage(in answer: String) -> Usage? {
    struct Answer: Decodable {
        struct Result: Decodable { let rateLimits: Limits }
        struct Limits: Decodable { let primary, secondary: Window? }
        struct Window: Decodable { let usedPercent: Double; let windowDurationMins: Int? }
        let result: Result
    }
    guard let limits = try? JSONDecoder().decode(Answer.self, from: Data(answer.utf8)).result.rateLimits else { return nil }
    let windows = [limits.primary, limits.secondary].compactMap { $0 }
    let week = 7 * 24 * 60
    let long = windows.filter { $0.windowDurationMins ?? 0 >= week }.max { $0.windowDurationMins! < $1.windowDurationMins! }
    var usage = Usage(fiveHours: windows.first { $0.windowDurationMins == 300 }.map { $0.usedPercent / 100 },
                      week: long.map { $0.usedPercent / 100 })
    if let minutes = long?.windowDurationMins, minutes > week { usage.weekName = localized("\(minutes / (24 * 60))d") }
    return usage.fiveHours == nil && usage.week == nil ? nil : usage
}

enum AI {
    case claude, codex

    var name: String { self == .claude ? "Claude" : "Codex" }
    var tool: String { self == .claude ? "Claude Code" : "Codex" }
    fileprivate var logout: [String] { self == .claude ? ["auth", "logout"] : ["logout"] }
    /// The app's own settings folder for the tool. Each folder has its own login, so the one in Terminal is never touched.
    fileprivate var home: URL {
        URL.applicationSupportDirectory.appendingPathComponent("LoadGlow/\(self)")
    }

    fileprivate var homeVariable: String { self == .claude ? "CLAUDE_CONFIG_DIR" : "CODEX_HOME" }

    /// For Terminal. Names the tool by its full path, because the user's shell may have an alias with another folder.
    func loginCommand(executable: String, home: String) -> String {
        func quoted(_ path: String) -> String { "'" + path.replacingOccurrences(of: "'", with: #"'\''"#) + "'" }
        return "env \(homeVariable)=\(quoted(home)) \(quoted(executable)) \(self == .claude ? "auth login" : "login")"
    }

    /// Apps opened from Finder do not get the shell's PATH, so look in the usual install folders.
    fileprivate static let toolFolders: [String] = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.claude/local"]
    }()

    /// A Mac can have several copies, for example an old one from an installer and a new one from Homebrew.
    fileprivate var executables: [URL] {
        Self.toolFolders.map { URL(fileURLWithPath: $0 + (self == .claude ? "/claude" : "/codex")) }
            .filter { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

/// The app's own login to one AI, made and kept by that AI's command-line tool.
@MainActor
final class AIAccount: ObservableObject {
    enum Connection { case unknown, connected, disconnected }

    @Published private(set) var connection = Connection.unknown
    /// The email of the connected account. Nil when not connected, or when the login has none.
    @Published private(set) var email: String?
    /// Nil until read, or if reading failed.
    @Published private(set) var usage: Usage?
    @Published private(set) var problem: String?
    /// No installed copy of the tool could tell whether it is logged in. Old versions of Claude Code cannot.
    @Published private(set) var cannotCheck = false
    /// Set once the login command is copied, until the login arrives.
    @Published private(set) var awaitsLogin = false
    /// The limit the user wants in the menu bar. Kept while the current login does not have it.
    @Published var limit: LimitChoice {
        didSet { UserDefaults.standard.set(limit.rawValue, forKey: "\(ai)Limit") }
    }
    let ai: AI
    var isInstalled: Bool { executable != nil }
    /// An unknown state counts, so a failed reading is visible in the menu bar instead of vanishing.
    var hasReading: Bool { isInstalled && (connection == .connected || connection == .unknown) }

    /// The copy in use. Moves on to another one when this one cannot tell the login state.
    private var executable: URL?
    private let executables: [URL]
    private var askedAt: Date?
    /// Readings that failed in a row, for example because the Mac just woke up without a network.
    private var failures = 0
    private var isUpdating = false
    private var task: Task<Void, Never>?

    init(_ ai: AI) {
        self.ai = ai
        executables = ai.executables
        executable = executables.first
        limit = UserDefaults.standard.string(forKey: "\(ai)Limit").flatMap(LimitChoice.init) ?? .week
        guard isInstalled else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.update()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    /// Each question starts a command, so usage is read only when it may have moved.
    /// Opening the panel also checks the login, which can expire.
    func update(panelOpened: Bool = false) async {
        guard isInstalled, !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }

        // The first check needs no last use, and searching a long history would hold it up.
        let lastUse = ai == .claude && askedAt != nil
            ? await Task.detached { findLogFiles(of: .claude).map(\.modified).max() }.value ?? .distantPast : .distantPast
        let age = askedAt.map { Date().timeIntervalSince($0) } ?? .infinity
        // The five-hour limit can start over while nothing is used, so an idle account is asked too, only less often.
        // Codex answers in a tenth of a second and leaves no sign of recent use, so it is always asked.
        let wasUsed = askedAt.map { lastUse > $0 } ?? true || ai == .codex
        let isDue = failures > 0 ? panelOpened || age > retryDelay(after: failures) : age > 900 || age > 300 && wasUsed
        guard isDue || panelOpened || awaitsLogin else { return }

        let (newConnection, newEmail) = await checkLogin()
        cannotCheck = newConnection == .unknown
        guard newConnection != .unknown else { return noteFailure() }
        let isChanged = newConnection != connection || newEmail != email
        // The old numbers may be another account's.
        if isChanged { usage = nil }
        connection = newConnection
        email = newEmail
        if newConnection == .connected { awaitsLogin = false }
        guard isDue || isChanged else { return }

        askedAt = Date()
        guard newConnection == .connected else { return failures = 0 }
        let answer: Usage?
        switch ai {
        case .claude:
            // No log file, and none of the user's hooks, for a request the user did not type.
            answer = await run(
                ["-p", "/usage", "--no-session-persistence", "--settings", #"{"disableAllHooks":true}"#])
                .flatMap { claudeUsage(in: $0.output) }
        case .codex:
            answer = await askCodex("account/rateLimits/read").flatMap(codexUsage)
        }
        guard connection == .connected else { return }
        guard let answer else { return noteFailure() }
        failures = 0
        usage = answer
    }

    /// Asks the copy in use first, then the others until one gives an answer.
    private func checkLogin() async -> (Connection, email: String?) {
        let current = executable
        for candidate in [current].compactMap({ $0 }) + executables.filter({ $0 != current }) {
            executable = candidate
            let status = switch ai {
            case .claude: await run(["auth", "status", "--json"])?.output
            case .codex: await askCodex("account/read")
            }
            let login = Self.login(of: ai, from: status)
            if login.0 != .unknown { return login }
        }
        executable = current
        return (.unknown, nil)
    }

    /// Keeps the last numbers through a short failure, but not so long that they mislead.
    private func noteFailure() {
        askedAt = Date()
        failures += 1
        if failures > 4 { usage = nil }
    }

    /// The app only hands over the command. Anthropic does not let other apps offer Claude's login, so the user runs it.
    func copyLoginCommand() {
        guard let executable else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ai.loginCommand(executable: executable.path, home: ai.home.path), forType: .string)
        awaitsLogin = true
    }

    func disconnect() async {
        guard connection == .connected else { return }
        connection = .unknown
        problem = nil
        while isUpdating { try? await Task.sleep(for: .milliseconds(100)) }
        isUpdating = true
        let result = await run(ai.logout)
        isUpdating = false
        if result?.succeeded != true {
            problem = localized("Could not log out.") + " " + (result?.lastError ?? localized("Try again."))
        }
        await refreshAfterChange()
    }

    private func refreshAfterChange() async {
        connection = .unknown
        email = nil
        usage = nil
        askedAt = nil
        failures = 0
        while isUpdating { try? await Task.sleep(for: .milliseconds(100)) }
        await update()
    }

    nonisolated static func login(of ai: AI, from status: String?) -> (Connection, email: String?) {
        struct Claude: Decodable { let loggedIn: Bool; let email: String? }
        struct Codex: Decodable {
            struct Result: Decodable {
                struct Account: Decodable { let email: String? }
                let account: Account?
                let requiresOpenaiAuth: Bool
            }
            let result: Result
        }
        let data = Data((status ?? "").utf8), decoder = JSONDecoder()
        switch ai {
        case .claude:
            guard let answer = try? decoder.decode(Claude.self, from: data) else { return (.unknown, nil) }
            return answer.loggedIn ? (.connected, answer.email) : (.disconnected, nil)
        case .codex:
            guard let answer = try? decoder.decode(Codex.self, from: data) else { return (.unknown, nil) }
            return answer.result.account.map { (.connected, $0.email) } ?? (.disconnected, nil)
        }
    }

    /// Codex has no command that prints usage, so ask the server it offers to editors. Returns the raw answer.
    private func askCodex(_ method: String) async -> String? {
        let requests = [
            #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"LoadGlow","version":"1.0"}}}"#,
            #"{"method":"initialized"}"#,
            #"{"id":2,"method":"\#(method)","params":{}}"#,
        ]
        struct ID: Decodable { let id: Int? }
        guard let process = makeProcess(["app-server"]) else { return nil }
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let limit = Task {
            try await Task.sleep(for: .seconds(30))
            process.terminate()
            // If a script started the server, only this ends the server itself.
            try? input.fileHandleForWriting.close()
        }
        defer {
            limit.cancel()
            process.terminate()
        }
        // Without this, writing to a server that already quit would end this app too.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        // The server quits when its input closes, so keep it open until the answer arrives.
        guard (try? input.fileHandleForWriting.write(contentsOf: Data((requests.joined(separator: "\n") + "\n").utf8))) != nil
        else { return nil }
        do {
            for try await line in output.fileHandleForReading.bytes.lines
            where (try? JSONDecoder().decode(ID.self, from: Data(line.utf8)))?.id == 2 { return line }
        } catch {}
        return nil
    }

    private struct Answer {
        let succeeded: Bool
        let output: String
        let errors: String
        var lastError: String? { errors.split(separator: "\n").last.map(String.init) }
    }

    private func run(_ arguments: [String]) async -> Answer? {
        guard let process = makeProcess(arguments) else { return nil }
        // Files and not pipes: a pipe stays open while anything the command started still runs, and reading it would
        // never end. They are deleted right away and live on only through these handles.
        guard let output = Self.temporaryFile(), let errors = Self.temporaryFile() else { return nil }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors

        let limit = Task {
            try await Task.sleep(for: .seconds(30))
            if process.isRunning { process.terminate() }
            try await Task.sleep(for: .seconds(3))
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        defer { limit.cancel() }
        let hasRun = await withCheckedContinuation { done in
            process.terminationHandler = { _ in done.resume(returning: true) }
            do { try process.run() } catch { done.resume(returning: false) }
        }
        guard hasRun else { return nil }
        func text(_ file: FileHandle) -> String {
            try? file.seek(toOffset: 0)
            return String(decoding: (try? file.readToEnd()) ?? Data(), as: UTF8.self)
        }
        return Answer(succeeded: process.terminationStatus == 0, output: text(output), errors: text(errors))
    }

    private static func temporaryFile() -> FileHandle? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { return nil }
        defer { try? FileManager.default.removeItem(at: url) }
        return try? FileHandle(forUpdating: url)
    }

    private func makeProcess(_ arguments: [String]) -> Process? {
        guard let executable else { return nil }
        // Codex refuses to start if its folder is missing. It keeps the login in there, so only the user may read it.
        guard (try? FileManager.default.createDirectory(at: ai.home, withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])) != nil else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CLAUDE") && !$0.key.hasPrefix("CODEX") }
        // Codex from npm is a script that needs node from the same folders.
        environment["PATH"] = (AI.toolFolders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        environment[ai.homeVariable] = ai.home.path
        process.environment = environment
        return process
    }
}
