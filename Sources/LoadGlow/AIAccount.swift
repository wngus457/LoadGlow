import Foundation

/// The limit whose usage the menu bar shows.
enum LimitChoice: String, CaseIterable {
    case fiveHours, week

    var name: String { self == .fiveHours ? "5시간" : "주간" }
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
    if let minutes = long?.windowDurationMins, minutes > week { usage.weekName = "\(minutes / (24 * 60))일" }
    return usage.fiveHours == nil && usage.week == nil ? nil : usage
}

enum AI {
    case claude, codex

    var name: String { self == .claude ? "Claude" : "Codex" }
    var tool: String { self == .claude ? "Claude Code" : "Codex" }
    fileprivate var login: [String] { self == .claude ? ["auth", "login"] : ["login"] }
    fileprivate var logout: [String] { self == .claude ? ["auth", "logout"] : ["logout"] }
    fileprivate var defaultHome: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(self == .claude ? ".claude" : ".codex")
    }

    /// Apps opened from Finder do not get the shell's PATH, so look in the usual install folders.
    fileprivate static let toolFolders: [String] = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.claude/local"]
    }()

    fileprivate var executable: URL? {
        Self.toolFolders.map { URL(fileURLWithPath: $0 + (self == .claude ? "/claude" : "/codex")) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

/// The login of one AI's command-line tool. Claude has one per settings folder; this follows the folder the user picked,
/// or else the one used most recently.
@MainActor
final class AIAccount: ObservableObject {
    enum Connection { case unknown, connected, disconnected, connecting }
    struct Login: Identifiable {
        let folder: String
        let email: String?
        var id: String { folder }
    }

    @Published private(set) var connection = Connection.unknown
    /// The email of the connected account. Nil when not connected, or when the login has none.
    @Published private(set) var email: String?
    /// Nil until read, or if reading failed.
    @Published private(set) var usage: Usage?
    @Published private(set) var home: URL
    @Published private(set) var problem: String?
    /// The limit the user wants in the menu bar. Kept while the current login does not have it.
    @Published var limit: LimitChoice {
        didSet { UserDefaults.standard.set(limit.rawValue, forKey: "\(ai)Limit") }
    }
    /// Name of the settings folder the user picked. Nil follows the one used most recently.
    @Published private(set) var pickedFolder: String?
    /// The logins to pick from. Empty when there is only one.
    @Published private(set) var logins: [Login] = []
    let ai: AI
    var isInstalled: Bool { executable != nil }

    private let executable: URL?
    private var askedAt: Date?
    private var loginsReadAt: Date?
    private var isUpdating = false
    private var login: Process?
    private var task: Task<Void, Never>?

    init(_ ai: AI) {
        self.ai = ai
        executable = ai.executable
        home = ai.defaultHome
        limit = UserDefaults.standard.string(forKey: "\(ai)Limit").flatMap(LimitChoice.init) ?? .week
        pickedFolder = UserDefaults.standard.string(forKey: "\(ai)Folder")
        guard isInstalled else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.update()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    /// Each question starts a command, so usage is read only when it may have moved.
    /// Opening the panel also checks the login, which may have changed in Terminal.
    func update(panelOpened: Bool = false) async {
        guard isInstalled, !isUpdating, connection != .connecting else { return }
        isUpdating = true
        defer { isUpdating = false }

        let logs = ai == .claude ? await Task.detached { findLogFiles(of: .claude) }.value : []
        // A picked folder that was deleted since falls back to the most recent one.
        let newHome = claudeFolders().first { ai == .claude && $0.lastPathComponent == pickedFolder }
            ?? logs.max { $0.modified < $1.modified }?.home ?? ai.defaultHome
        let lastUse = logs.lazy.filter { $0.home == newHome }.map(\.modified).max() ?? .distantPast
        let age = askedAt.map { Date().timeIntervalSince($0) } ?? .infinity
        // The five-hour limit can start over while nothing is used, so an idle account is asked too, only less often.
        // Codex answers in a tenth of a second and leaves no sign of recent use, so it is always asked.
        let wasUsed = askedAt.map { lastUse > $0 } ?? true || ai == .codex
        let isDue = newHome != home || age > 900 || age > 300 && wasUsed
        guard isDue || panelOpened else { return }

        let status = switch ai {
        case .claude: await run(["auth", "status", "--json"], home: newHome)?.output
        case .codex: await askCodex("account/read")
        }
        guard connection != .connecting else { return }
        let (newConnection, newEmail) = Self.login(of: ai, from: status)
        let isChanged = newConnection != connection || newEmail != email
        home = newHome
        connection = newConnection
        email = newEmail
        guard isDue || isChanged else { return }

        askedAt = Date()
        guard newConnection == .connected else { return usage = nil }
        let answer: Usage?
        switch ai {
        case .claude:
            // No log file, and none of the user's hooks, for a request the user did not type.
            answer = await run(
                ["-p", "/usage", "--no-session-persistence", "--settings", #"{"disableAllHooks":true}"#], home: newHome)
                .flatMap { claudeUsage(in: $0.output) }
        case .codex:
            answer = await askCodex("account/rateLimits/read").flatMap(codexUsage)
        }
        guard connection == .connected, home == newHome else { return }
        usage = answer
    }

    /// Follows one settings folder, or the most recently used one if nil.
    func pick(folder: String?) async {
        pickedFolder = folder
        UserDefaults.standard.set(folder, forKey: "\(ai)Folder")
        while isUpdating { try? await Task.sleep(for: .milliseconds(100)) }
        await update()
    }

    /// Asks every settings folder who is logged in there. Each question starts a command, so the answers are kept a while.
    func readLogins() async {
        guard ai == .claude, isInstalled, loginsReadAt.map({ Date().timeIntervalSince($0) > 900 }) ?? true else { return }
        loginsReadAt = Date()
        let folders = claudeFolders()
        guard folders.count > 1 else { return logins = [] }
        var found: [Login] = []
        for folder in folders {
            let status = await run(["auth", "status", "--json"], home: folder)?.output
            found.append(Login(folder: folder.lastPathComponent, email: Self.login(of: ai, from: status).email))
        }
        logins = found
    }

    /// Opens the browser and waits for the login to finish there.
    func connect() async {
        guard connection == .disconnected else { return }
        connection = .connecting
        problem = nil
        let result = await run(ai.login, home: home, timeout: 600) { self.login = $0 }
        let wasCancelled = login == nil
        login = nil
        if !wasCancelled, result?.succeeded != true {
            problem = "연결하지 못했습니다. \(result?.lastError ?? "다시 시도하세요.")"
        }
        await refreshAfterChange()
    }

    func cancelConnect() {
        login?.terminate()
        login = nil
    }

    /// The app keeps no login of its own, so disconnecting is logging the tool out.
    func disconnect() async {
        guard connection == .connected else { return }
        connection = .unknown
        problem = nil
        let result = await run(ai.logout, home: home)
        if result?.succeeded != true {
            problem = "연결을 해제하지 못했습니다. \(result?.lastError ?? "다시 시도하세요.")"
        }
        await refreshAfterChange()
    }

    private func refreshAfterChange() async {
        connection = .unknown
        email = nil
        usage = nil
        askedAt = nil
        loginsReadAt = nil
        await update()
        await readLogins()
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
        guard let process = makeProcess(["app-server"], home: home) else { return nil }
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let limit = Task {
            try await Task.sleep(for: .seconds(30))
            process.terminate()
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

    private func run(_ arguments: [String], home: URL, timeout: Double = 30,
                     started: (Process) -> Void = { _ in }) async -> Answer? {
        guard let process = makeProcess(arguments, home: home) else { return nil }
        let output = Pipe(), errors = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors
        guard (try? process.run()) != nil else { return nil }
        started(process)

        let limit = Task {
            try await Task.sleep(for: .seconds(timeout))
            process.terminate()
        }
        defer { limit.cancel() }
        // Both pipes are drained at once, or a full one would block the command.
        async let outputData = Task.detached { output.fileHandleForReading.readDataToEndOfFile() }.value
        async let errorData = Task.detached { errors.fileHandleForReading.readDataToEndOfFile() }.value
        let (text, errorText) = await (String(decoding: outputData, as: UTF8.self), String(decoding: errorData, as: UTF8.self))
        await Task.detached { process.waitUntilExit() }.value
        return Answer(succeeded: process.terminationStatus == 0, output: text, errors: errorText)
    }
    private func makeProcess(_ arguments: [String], home: URL) -> Process? {
        guard let executable else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CLAUDE") }
        // Codex from npm is a script that needs node from the same folders.
        environment["PATH"] = (AI.toolFolders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        // Setting this for the default folder makes Claude Code look for a different login.
        if home != ai.defaultHome { environment["CLAUDE_CONFIG_DIR"] = home.path }
        process.environment = environment
        return process
    }
}
