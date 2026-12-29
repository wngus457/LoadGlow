import SwiftUI

struct AppLists: View {
    @ObservedObject var ranking: AppRanking

    var body: some View {
        VStack(spacing: 10) {
            list(localized("Apps using the most CPU"), symbol: "cpu.fill", ranking.byCPU, color: .cpuGlow, value: \.cpu) {
                String(format: "%.1f%%", $0.cpu * 100)
            }
            list(localized("Apps using the most memory"), symbol: "memorychip.fill", ranking.byMemory, color: .memoryGlow,
                 value: { Double($0.memory) }) {
                memorySize($0.memory)
            }
        }
        .onHover { ranking.holdsOrder = $0 }
    }

    /// The symbol and color are the ones in the menu bar, so the list explains the icon.
    private func list(_ title: String, symbol: String, _ usages: [AppUsage], color: NSColor,
                      value: @escaping (AppUsage) -> Double, label: @escaping (AppUsage) -> String) -> some View {
        let largest = usages.map(value).max() ?? 0
        // Always five, so the panel keeps its height while loading or after an app quits.
        // Zero while loading, so the color soaks in when the panel appears.
        let shares = (0..<5).map { ranking.hasLoaded && $0 < usages.count && largest > 0 ? value(usages[$0]) / largest : 0 }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(Color(nsColor: color)).frame(width: 22)
                Text(title)
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, inset)
            VStack(spacing: 0) {
                ForEach(usages) { usage in
                    AppRow(usage: usage, label: label(usage), stage: ranking.stage(of: usage),
                           quit: { ranking.quit(usage) }, forceQuit: { ranking.forceQuit(usage) })
                }
            }
            .frame(maxWidth: .infinity, minHeight: rowHeight * 5, alignment: .top)
            .background(alignment: .topLeading) { Stain(shares: shares, color: Color(nsColor: color)) }
        }
    }
}

struct AppRow: View {
    let usage: AppUsage
    let label: String
    let stage: QuitStage
    let quit: () -> Void
    let forceQuit: () -> Void

    @State private var isPointed = false

    private var name: String { usage.app.localizedName ?? localized("Unnamed app") }

    var body: some View {
        HStack(spacing: 7) {
            Image(nsImage: usage.app.icon ?? NSImage())
                .resizable()
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            Text(name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            switch stage {
            case .idle:
                Text(label).font(.system(size: 14, weight: .semibold).width(.condensed).monospacedDigit())
                Button(localized("Quit"), action: quit)
                    .buttonStyle(QuietButton(isRaised: isPointed))
                    .accessibilityLabel(localized("Quit \(name)"))
            case .waiting:
                Text(localized("Quitting")).font(.system(size: 12)).opacity(0.7)
            case .stuck:
                Button(localized("Force Quit"), action: forceQuit)
                    .buttonStyle(QuietButton(isDestructive: true))
                    .help(localized("Unsaved changes will be lost"))
                    .accessibilityLabel(localized("Force quit \(name)"))
            }
        }
        .padding(.horizontal, inset)
        .frame(height: rowHeight)
        .rowHighlight(isPointed)
        .onHover { isPointed = $0 }
    }
}
