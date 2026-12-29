import SwiftUI

/// Everything about one AI: the account, how much of its limit is used, and the agents working now.
struct AccountRow: View {
    @ObservedObject var account: AIAccount
    @ObservedObject var agents: AgentMonitor
    @State private var isConfirming = false
    @State private var isPicking = false
    @State private var isPointed = false

    private var folder: String { (account.home.path as NSString).abbreviatingWithTildeInPath }

    /// The three most recent, by name so that rows do not trade places.
    private var sessions: [AgentSession] {
        agents.sessions.filter { $0.ai == account.ai }.prefix(3).sorted { ($0.project, $0.id) < ($1.project, $1.id) }
    }

    private var status: String {
        if !account.isInstalled { return "설치한 뒤 이 앱을 다시 여세요" }
        return switch account.connection {
        case .connected: account.email ?? "API 키로 연결됨"
        case .disconnected: "연결 안 됨"
        case .connecting: "브라우저에서 로그인을 마치세요"
        case .unknown: "확인 중"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(nsImage: account.ai.logo(size: 18))
                    .foregroundStyle(Color(nsColor: account.ai.logoColor))
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(account.ai.name).font(.system(size: 13, weight: .semibold))
                        if account.connection == .connected, let usage = account.usage {
                            limits(usage)
                        }
                    }
                    Group {
                        if account.logins.count > 1, account.connection != .connecting { accountButton } else { statusText }
                    }
                    .opacity(0.7)
                    .help(status)
                }
                Spacer(minLength: 4)
                if !isConfirming { action }
            }
            .padding(.horizontal, inset)
            .frame(height: 42)
            .rowHighlight(isPointed)
            .onHover { isPointed = $0 }

            if isPicking {
                VStack(spacing: 0) {
                    loginRow("자동", detail: "가장 최근에 쓴 계정", folder: nil)
                    // Two folders can hold the same account, so the folder is named too.
                    ForEach(account.logins) { loginRow($0.email ?? "연결 안 됨", detail: "~/\($0.folder)", folder: $0.folder) }
                }
                .padding(.leading, inset + 10)
                .padding(.trailing, inset)
                .padding(.vertical, 4)
            }
            if isConfirming {
                // One account can be logged in from several folders, and only this one is logged out.
                note("터미널에서 \(folder) 폴더로 쓰는 \(account.ai.tool)도 로그아웃됩니다.")
                // Cancel takes the place of the first button, so a double click does not log out.
                HStack {
                    Button("연결 해제") {
                        isConfirming = false
                        Task { await account.disconnect() }
                    }
                    .buttonStyle(QuietButton(isDestructive: true))
                    Spacer()
                    Button("취소") { isConfirming = false }.buttonStyle(QuietButton(isRaised: true))
                }
                .padding(.leading, inset + 29)
                .padding(.trailing, inset)
                .padding(.vertical, 6)
            }
            if let problem = account.problem { note(problem).padding(.bottom, 6) }

            VStack(spacing: 0) { ForEach(sessions) { sessionRow($0) } }
                .background(alignment: .topLeading) {
                    // The same scale and color as the menu bar icon: how fast tokens are used now, not the total.
                    Stain(shares: sessions.map { tokenActivity(perMinute: $0.lastMinute) },
                          color: Color(nsColor: account.ai.logoColor), reach: 320,
                          depth: account.ai == .codex ? 0.5 : 1)
                }
        }
        .task {
            await account.update(panelOpened: true)
            await account.readLogins()
        }
        .onDisappear {
            isConfirming = false
            isPicking = false
        }
        // The question names one folder, so it does not carry over to another.
        .onChange(of: account.home) { _ in isConfirming = false }
        .onChange(of: account.connection) { _ in isConfirming = false }
    }

    /// The filled limit is the number in the menu bar. With only one limit there is nothing to choose, so no buttons.
    @ViewBuilder private func limits(_ usage: Usage) -> some View {
        let available = LimitChoice.allCases.filter { usage[$0] != nil }
        HStack(spacing: 2) {
            ForEach(available, id: \.self) { choice in
                let isChosen = choice == usage.shown(for: account.limit), name = usage.name(of: choice)
                let text = Text("\(name) \(percent(usage[choice] ?? 0))%")
                    .font(.system(size: 12).monospacedDigit())
                    .lineLimit(1)
                if available.count > 1 {
                    Button { account.limit = choice } label: {
                        text
                            .opacity(isChosen ? 1 : 0.7)
                            .padding(.horizontal, 6)
                            .frame(height: 18)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.ink.opacity(isChosen ? 0.18 : 0.05)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("메뉴바에 \(name) 한도를 표시합니다.")
                    .accessibilityLabel("\(account.ai.name) \(name) 한도를 메뉴바에 표시")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                } else {
                    text
                }
            }
        }
    }

    private var statusText: some View {
        Text(status).font(.system(size: 12)).fontWidth(.condensed).lineLimit(1).truncationMode(.middle)
    }

    private var accountButton: some View {
        Button { isPicking.toggle() } label: {
            HStack(spacing: 3) {
                statusText
                Image(systemName: isPicking ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(account.ai.name) 계정 선택, 현재 \(status)")
    }

    private func loginRow(_ title: String, detail: String, folder: String?) -> some View {
        let isPicked = account.pickedFolder == folder
        return Button {
            isPicking = false
            Task { await account.pick(folder: folder) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).opacity(isPicked ? 1 : 0)
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(detail).opacity(0.7).lineLimit(1)
            }
            .font(.system(size: 12))
            .fontWidth(.condensed)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(detail)")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func sessionRow(_ session: AgentSession) -> some View {
        HStack(spacing: 10) {
            Text(session.project).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if let tokens = session.tokens {
                if session.lastMinute > 0 {
                    Text("최근 1분 \(shortTokens(session.lastMinute))")
                        .font(.system(size: 12).width(.condensed).monospacedDigit())
                }
                Text("누적 \(shortTokens(tokens))")
                    .font(.system(size: 14, weight: .semibold).width(.condensed).monospacedDigit())
            } else {
                Text("토큰을 읽을 수 없음").font(.system(size: 12))
            }
        }
        .padding(.leading, inset + 29)
        .padding(.trailing, inset)
        .frame(height: rowHeight)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var action: some View {
        if account.isInstalled {
            switch account.connection {
            case .connected:
                Button("연결 해제") {
                    isConfirming = true
                    isPicking = false
                }
                    .buttonStyle(QuietButton(isRaised: isPointed))
                    .accessibilityLabel("\(account.ai.name) 연결 해제")
            case .disconnected:
                Button("웹으로 연결") { Task { await account.connect() } }
                    .buttonStyle(QuietButton(isRaised: true))
                    .accessibilityLabel("\(account.ai.name) 웹으로 연결")
            case .connecting:
                Button("취소") { account.cancelConnect() }.buttonStyle(QuietButton(isRaised: true))
            case .unknown: EmptyView()
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, inset + 29)
            .padding(.trailing, inset)
    }
}
