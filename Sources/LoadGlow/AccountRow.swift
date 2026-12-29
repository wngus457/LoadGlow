import SwiftUI

/// Everything about one AI: the account, how much of its limit is used, and the agents working now.
struct AccountRow: View {
    @ObservedObject var account: AIAccount
    @ObservedObject var agents: AgentMonitor
    @State private var isPointed = false
    @State private var pointedLimit: LimitChoice?
    @State private var isConfirming = false

    /// The three most recent, by name so that rows do not trade places.
    private var sessions: [AgentSession] {
        account.connection == .disconnected ? [] : agents.sessions.filter { $0.ai == account.ai }.prefix(3).sorted { ($0.project, $0.id) < ($1.project, $1.id) }
    }

    private var status: String {
        if !account.isInstalled { return localized("Install it, then reopen this app") }
        return switch account.connection {
        case .connected: account.email ?? localized("Connected with an API key")
        case .disconnected: account.awaitsLogin ? localized("Paste the command into Terminal") : localized("Not connected")
        case .unknown: account.cannotCheck ? localized("Could not check. Update \(account.ai.tool)") : localized("Checking")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(nsImage: account.ai.icon(size: 18))
                    .foregroundStyle(Color(nsColor: account.ai.color))
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(account.ai.name).font(.system(size: 13, weight: .semibold))
                        if account.connection == .connected, let usage = account.usage {
                            limits(usage)
                        }
                    }
                    Text(status)
                        .font(.system(size: 12)).fontWidth(.condensed)
                        .lineLimit(1).truncationMode(.middle)
                        .opacity(0.7)
                        .help(status)
                }
                Spacer(minLength: 4)
                action
            }
            .padding(.horizontal, inset)
            .frame(height: 42)
            .rowHighlight(isPointed)
            .onHover { isPointed = $0 }

            if isConfirming, account.connection == .connected {
                note(localized("To log back in, you will need to use Terminal."))
                // Cancel takes the place of the first button, so a double click does not log out.
                HStack {
                    Button(localized("Log Out")) {
                        isConfirming = false
                        Task { await account.disconnect() }
                    }
                    .buttonStyle(QuietButton(isDestructive: true))
                    .accessibilityLabel(localized("Confirm logging out of \(account.ai.name)"))
                    Spacer()
                    Button(localized("Cancel")) { isConfirming = false }.buttonStyle(QuietButton(isRaised: true))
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
                          color: Color(nsColor: account.ai.color), reach: 320,
                          depth: account.ai == .codex ? 0.5 : 1)
                }
        }
        .task { await account.update(panelOpened: true) }
        .onDisappear { isConfirming = false }
    }

    /// The filled limit is the number in the menu bar. With only one limit there is nothing to choose, so no buttons.
    @ViewBuilder private func limits(_ usage: Usage) -> some View {
        let available = LimitChoice.allCases.filter { usage[$0] != nil }
        HStack(spacing: 2) {
            ForEach(available, id: \.self) { choice in
                let isChosen = choice == usage.shown(for: account.limit), name = usage.name(of: choice)
                let isPointed = pointedLimit == choice
                let text = Text("\(name) \(percent(usage[choice] ?? 0))%")
                    .font(.system(size: 12).monospacedDigit())
                    .lineLimit(1)
                    // Only shrinks when both limits are near 100%.
                    .minimumScaleFactor(0.8)
                if available.count > 1 {
                    Button { account.limit = choice } label: {
                        text
                            .opacity(isChosen || isPointed ? 1 : 0.7)
                            .padding(.horizontal, 6)
                            .frame(height: 18)
                            .background(RoundedRectangle(cornerRadius: 5)
                                .fill(Color.ink.opacity(isPointed ? (isChosen ? 0.35 : 0.25) : isChosen ? 0.18 : 0.05)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // The next button can report the pointer before this one reports that it left.
                    .onHover { if $0 { pointedLimit = choice } else if pointedLimit == choice { pointedLimit = nil } }
                    .help(localized("Shows the \(name) limit in the menu bar."))
                    .accessibilityLabel(localized("Show the \(account.ai.name) \(name) limit in the menu bar"))
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                } else {
                    text
                }
            }
        }
    }

    private func sessionRow(_ session: AgentSession) -> some View {
        HStack(spacing: 10) {
            Text(session.project).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if let tokens = session.tokens {
                if session.lastMinute > 0 {
                    Text(localized("Last min \(shortTokens(session.lastMinute))"))
                        .font(.system(size: 12).width(.condensed).monospacedDigit())
                }
                Text(localized("Total \(shortTokens(tokens))"))
                    .font(.system(size: 14, weight: .semibold).width(.condensed).monospacedDigit())
            } else {
                Text(localized("Tokens unreadable")).font(.system(size: 12))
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
                if !isConfirming {
                    Button(localized("Log Out")) { isConfirming = true }
                        .buttonStyle(QuietButton(isRaised: isPointed))
                        .accessibilityLabel(localized("Log out of \(account.ai.name)"))
                }
            case .disconnected:
                Button(account.awaitsLogin ? localized("Copy Again") : localized("Copy Login Command")) { account.copyLoginCommand() }
                    .buttonStyle(QuietButton(isRaised: true))
                    .help(localized("Paste the copied command into Terminal to log in."))
                    .accessibilityLabel(localized("Copy the \(account.ai.name) login command"))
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
