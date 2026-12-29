import Foundation

/// A Claude Code session, including the subagents it started, or a Codex session.
struct AgentSession: Identifiable, Equatable {
    let id: String
    let ai: AI
    let project: String
    /// Input, output and cache writes. Cache reads are left out: they repeat the same context on every
    /// response and would drown the rest. Nil when the log could not be understood.
    let tokens: Int?
    let lastMinute: Int
}

// shortcut: these log formats are internal to Claude Code and Codex and can change in any release;
// switch to their OpenTelemetry metrics if they break often.
struct SessionLog {
    private struct ClaudeRecord: Decodable {
        struct Message: Decodable {
            struct Usage: Decodable {
                let input_tokens: Int
                let output_tokens: Int
                let cache_creation_input_tokens: Int?
            }
            let id: String
            let usage: Usage
        }
        let timestamp: String
        let cwd: String?
        let message: Message
    }

    private struct CodexRecord: Decodable {
        struct Payload: Decodable {
            struct Info: Decodable { let total_token_usage, last_token_usage: Usage }
            struct Usage: Decodable { let input_tokens, cached_input_tokens, output_tokens, total_tokens: Int }
            let cwd: String?
            let info: Info?
        }
        let timestamp: String
        let payload: Payload
    }

    let ai: AI
    private(set) var project: String?
    private(set) var isUnreadable = false
    private var responses: [String: (tokens: Int, at: Date)] = [:]
    private var offset: UInt64 = 0
    private var partialLine = Data()

    init(_ ai: AI) { self.ai = ai }

    var tokens: Int { responses.values.reduce(0) { $0 + $1.tokens } }
    func tokens(since date: Date) -> Int { responses.values.reduce(0) { $1.at >= date ? $0 + $1.tokens : $0 } }

    /// Reads only what was added since the last call; logs can be hundreds of megabytes.
    mutating func update(from file: URL) {
        guard let handle = try? FileHandle(forReadingFrom: file), let end = try? handle.seekToEnd() else { return }
        defer { try? handle.close() }
        if end < offset { self = SessionLog(ai) }
        guard end > offset, (try? handle.seek(toOffset: offset)) != nil else { return }
        while autoreleasepool(invoking: {
            guard let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty else { return false }
            offset += UInt64(chunk.count)
            add(chunk)
            return true
        }) {}
    }

    mutating func add(_ chunk: Data) {
        partialLine.append(chunk)
        guard let lastNewline = partialLine.lastIndex(of: 10) else { return }
        for line in partialLine[..<lastNewline].split(separator: 10) { addLine(line) }
        partialLine = Data(partialLine[(lastNewline + 1)...])
    }

    private mutating func addLine(_ line: Data) {
        func has(_ text: String) -> Bool { line.range(of: Data(text.utf8)) != nil }
        switch ai {
        case .claude:
            guard has(#""usage":"#), has(#""type":"assistant""#) else { return }
            guard let record = try? JSONDecoder().decode(ClaudeRecord.self, from: line), let at = date(record.timestamp)
            else { return isUnreadable = true }
            setProject(record.cwd)
            let usage = record.message.usage
            // One response is logged as several lines that repeat its usage, so key by response.
            responses[record.message.id] = (
                usage.input_tokens + usage.output_tokens + (usage.cache_creation_input_tokens ?? 0), at)
        case .codex:
            guard has(#""type":"token_count""#) || project == nil && has(#""type":"session_meta""#) else { return }
            guard let record = try? JSONDecoder().decode(CodexRecord.self, from: line), let at = date(record.timestamp)
            else { return isUnreadable = true }
            setProject(record.payload.cwd)
            guard let info = record.payload.info else { return }
            // The same count is logged again when only the plan limits change, so key by the running total.
            let key = String(info.total_token_usage.total_tokens), last = info.last_token_usage
            if responses[key] == nil {
                responses[key] = (max(last.input_tokens - last.cached_input_tokens, 0) + last.output_tokens, at)
            }
        }
    }

    private mutating func setProject(_ folder: String?) {
        project = project ?? folder.map { ($0 as NSString).lastPathComponent }
    }

    private func date(_ text: String) -> Date? {
        try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true))
    }
}

struct LogFile {
    let ai: AI
    let url: URL
    /// The Claude settings folder it belongs to, such as ~/.claude.
    let home: URL
    let session: String
    var modified: Date
}

/// Claude Code's settings folders, such as ~/.claude. Each has its own login.
func claudeFolders() -> [URL] {
    let files = FileManager.default
    return ((try? files.contentsOfDirectory(at: files.homeDirectoryForCurrentUser, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.lastPathComponent.hasPrefix(".claude") && files.fileExists(atPath: $0.appendingPathComponent("projects").path) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
}

func findLogFiles(of ai: AI) -> [LogFile] {
    let files = FileManager.default
    let homes = switch ai {
    case .claude: claudeFolders()
    case .codex: [files.homeDirectoryForCurrentUser.appendingPathComponent(".codex")]
    }
    return homes.flatMap { home -> [LogFile] in
        let folder = home.appendingPathComponent(ai == .claude ? "projects" : "sessions")
        guard let all = files.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
        return all.compactMap { item in
            guard let url = item as? URL, url.pathExtension == "jsonl",
                  let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            else { return nil }
            // Claude: <project>/<session>.jsonl, or <project>/<session>/subagents/<agent>.jsonl
            // Codex: <year>/<month>/<day>/<session>.jsonl
            let parts = url.pathComponents.dropFirst(folder.pathComponents.count)
            guard let session = ai == .claude ? parts.dropFirst().first : parts.last else { return nil }
            return LogFile(ai: ai, url: url, home: home, session: (session as NSString).deletingPathExtension, modified: modified)
        }
    }
}

actor LogReader {
    private var logs: [URL: SessionLog] = [:]
    /// Files of sessions used in the last hour.
    private var files: [LogFile] = []
    private var scannedAt = Date.distantPast

    /// Walking every log folder is slow, so in between only the files already known are checked.
    /// A new session can therefore take 30 seconds to appear.
    private func refreshFiles(now: Date) {
        if now.timeIntervalSince(scannedAt) > 30 {
            let all = findLogFiles(of: .claude) + findLogFiles(of: .codex)
            let recent = Set(all.filter { now.timeIntervalSince($0.modified) < 3600 }.map(\.session))
            files = all.filter { recent.contains($0.session) }
            scannedAt = now
        } else {
            for index in files.indices {
                let attributes = try? FileManager.default.attributesOfItem(atPath: files[index].url.path)
                files[index].modified = attributes?[.modificationDate] as? Date ?? files[index].modified
            }
        }
    }

    /// Sessions that wrote something in the last five minutes, most recent first.
    func activeSessions(now: Date = Date()) -> [AgentSession] {
        refreshFiles(now: now)
        let sessions = Dictionary(grouping: files, by: \.session)
            .mapValues { (files: $0, modified: $0.map(\.modified).max()!) }
            .filter { now.timeIntervalSince($0.value.modified) < 300 }
            .sorted { $0.value.modified > $1.value.modified }
        let current = Set(sessions.flatMap { $0.value.files.map(\.url) })
        logs = logs.filter { current.contains($0.key) }

        return sessions.map { id, session in
            // Shortest path first: the main log names the project, subagent logs only add tokens.
            let read = session.files.sorted { $0.url.path.count < $1.url.path.count }.map { file in
                logs[file.url, default: SessionLog(file.ai)].update(from: file.url)
                return logs[file.url]!
            }
            return AgentSession(
                id: id, ai: read[0].ai, project: read.lazy.compactMap(\.project).first ?? read[0].ai.name,
                tokens: read.contains(where: \.isUnreadable) ? nil : read.reduce(0) { $0 + $1.tokens },
                lastMinute: read.reduce(0) { $0 + $1.tokens(since: now.addingTimeInterval(-60)) })
        }
    }
}

@MainActor
final class AgentMonitor: ObservableObject {
    @Published private(set) var sessions: [AgentSession] = []
    private var task: Task<Void, Never>?

    init() {
        task = Task { [weak self] in
            let reader = LogReader()
            while !Task.isCancelled {
                let sessions = await reader.activeSessions()
                if self?.sessions != sessions { self?.sessions = sessions }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func activity(of ai: AI) -> Double {
        tokenActivity(perMinute: sessions.filter { $0.ai == ai }.reduce(0) { $0 + $1.lastMinute })
    }
}

/// 0 up to 500 tokens a minute, 1 from 50,000. Logarithmic, because one response can be a hundred times another.
func tokenActivity(perMinute tokens: Int) -> Double {
    min(max(log10(Double(max(tokens, 1)) / 500) / 2, 0), 1)
}

/// 950, 31.7k, 1.2m: the units AI tools use, whatever the Mac's language.
func shortTokens(_ tokens: Int) -> String {
    tokens.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(Locale(identifier: "en_US")))
        .lowercased()
}
