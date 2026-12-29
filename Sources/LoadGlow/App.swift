import ServiceManagement
import SwiftUI

@main
struct LoadGlowApp: App {
    @StateObject private var stats = SystemStats()
    @StateObject private var claude = AIAccount(.claude)
    @StateObject private var codex = AIAccount(.codex)
    @StateObject private var agents = AgentMonitor()
    @StateObject private var updater = Updater()
    @AppStorage("cpuInMenuBar") private var showsCPU = true
    @AppStorage("memoryInMenuBar") private var showsMemory = true
    @AppStorage("claudeInMenuBar") private var showsClaude = true
    @AppStorage("codexInMenuBar") private var showsCodex = true

    init() { Task { await offerToRemoveInstaller() } }

    var body: some Scene {
        MenuBarExtra {
            Panel(accounts: [claude, codex], agents: agents, updater: updater)
        } label: {
            // With every reading off, an icon stays, or there would be nothing to click to turn one back on.
            Image(nsImage: readings.isEmpty ? symbol("cpu.fill")(15) : menuBarImage(readings))
                .accessibilityLabel(readings.isEmpty ? "LoadGlow" : readings.map { "\($0.name) \($0.text)" }.joined(separator: ", "))
        }
        .menuBarExtraStyle(.window)
    }

    private var readings: [Reading] {
        var readings: [Reading] = []
        if showsCPU {
            readings.append(Reading(name: "CPU", icon: symbol("cpu.fill"), text: "\(percent(stats.now.cpu))%",
                                    glow: (stats.now.cpu, .cpuGlow)))
        }
        if showsMemory {
            readings.append(Reading(name: localized("Memory"), icon: symbol("memorychip.fill"), text: "\(percent(stats.now.memory))%",
                                    glow: (stats.now.memory, .memoryGlow)))
        }
        for (account, isShown) in [(claude, showsClaude), (codex, showsCodex)] where isShown && account.hasReading {
            let usage = account.usage, limit = usage?.shown(for: account.limit) ?? account.limit
            readings.append(Reading(name: localized("\(account.ai.name) \(usage?.name(of: limit) ?? limit.name) limit"), icon: TokenStack.icon,
                                    text: usage?[limit].map { "\(percent($0))%" } ?? "–",
                                    glow: (agents.activity(of: account.ai), account.ai.color),
                                    restingColor: account.ai.restingColor, isStack: true))
        }
        return readings
    }
}

struct Reading {
    let name: String
    /// Draws the icon to fit text of the given size.
    let icon: (CGFloat) -> NSImage
    let text: String
    /// Spreads color from the middle of the icon; the higher the level, the further it reaches.
    let glow: (level: Double, color: NSColor)
    var restingColor = NSColor.labelColor
    /// Lights whole tokens from the bottom up instead of spreading.
    var isStack = false
}

func percent(_ fraction: Double) -> Int { Int((min(max(fraction, 0), 1) * 100).rounded()) }

func memorySize(_ bytes: Int64) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .memory
    formatter.allowedUnits = [.useMB, .useGB]
    formatter.allowsNonnumericFormatting = false
    return formatter.string(fromByteCount: bytes)
}

private func symbol(_ name: String) -> (CGFloat) -> NSImage {
    { size in
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium)) ?? NSImage()
    }
}

/// How much of the glow color shows at `distance` from the middle, where 1 is the edge of the icon.
func glowStrength(at distance: Double, level: Double) -> Double {
    let softEdge = 0.4
    return min(max((level * (1 + softEdge) - distance) / softEdge, 0), 1)
}

private func draw(_ icon: NSImage, in rect: NSRect, glow: (level: Double, color: NSColor), restingColor: NSColor, isStack: Bool) {
    let shades = stride(from: 0.0, through: 1.0, by: 0.1).map {
        glow.color.withAlphaComponent(glowStrength(at: $0, level: glow.level)).cgColor
    }
    guard let context = NSGraphicsContext.current?.cgContext,
          let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shades as CFArray, locations: nil)
    else { return }

    context.saveGState()
    context.clip(to: rect.insetBy(dx: -1, dy: -1))
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.setFillColor(restingColor.cgColor)
    context.fill(rect)

    if isStack {
        context.setFillColor(glow.color.cgColor)
        context.fill(NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * TokenStack.litHeight(at: glow.level)))
    } else {
        // Stretched to the icon's shape, so a wide icon fills as evenly as a square one.
        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.scaleBy(x: rect.width / 2, y: rect.height / 2)
        context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1,
                                   options: .drawsAfterEndLocation)
        context.restoreGState()
    }

    // Cut the painted square to the icon's shape. A layer also clears the half-covered pixels at its edges.
    context.setBlendMode(.destinationIn)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    icon.draw(in: rect)
    context.endTransparencyLayer()
    context.endTransparencyLayer()
    context.restoreGState()
}

/// MenuBarExtra labels show only one image and one text, so all readings are drawn into one image.
/// The colors are resolved while drawing, so they follow each menu bar's light or dark look.
/// Drawn with AppKit because ImageRenderer aborts when it runs while the app's scene is being built.
func menuBarImage(_ readings: [Reading]) -> NSImage {
    // macOS hides an item that does not fit beside the notch, so more than three readings are stacked in two rows.
    let rows = readings.count > 3 ? 2 : 1
    // The fewer readings, the more room each one has.
    let (iconSize, fontSize): (CGFloat, CGFloat) = switch readings.count {
    case 1: (17, 14)
    case 2: (16, 13.5)
    case 3: (15, 13)
    default: (11, 10.5)
    }
    let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .medium)
    let drawn = readings.map { reading in
        (icon: reading.icon(iconSize),
         text: NSAttributedString(string: reading.text, attributes: [.font: font, .foregroundColor: NSColor.labelColor]),
         glow: reading.glow, restingColor: reading.restingColor, isStack: reading.isStack)
    }
    // Room for two digits at all times, so the menu bar does not shift between 9% and 10%.
    let minTextWidth = NSAttributedString(string: "00%", attributes: [.font: font]).size().width
    let columns = stride(from: 0, to: drawn.count, by: rows).map { start in
        let cells = Array(drawn[start..<min(start + rows, drawn.count)])
        return (cells: cells, iconWidth: cells.map(\.icon.size.width).max()!,
                textWidth: max(minTextWidth, cells.map { $0.text.size().width }.max()!))
    }
    let iconGap: CGFloat = 3, columnGap: CGFloat = 6, height: CGFloat = 24
    let width = columns.reduce(-columnGap) { $0 + $1.iconWidth + iconGap + $1.textWidth + columnGap }

    let image = NSImage(size: NSSize(width: ceil(width), height: height), flipped: false) { _ in
        var x: CGFloat = 0
        for column in columns {
            for (row, cell) in column.cells.enumerated() {
                let middle = height - height / CGFloat(rows) * (CGFloat(row) + 0.5)
                let size = cell.icon.size
                draw(cell.icon, in: NSRect(x: x + (column.iconWidth - size.width) / 2, y: middle - size.height / 2,
                                           width: size.width, height: size.height), glow: cell.glow, restingColor: cell.restingColor, isStack: cell.isStack)
                cell.text.draw(at: NSPoint(x: x + column.iconWidth + iconGap, y: middle - cell.text.size().height / 2))
            }
            x += column.iconWidth + iconGap + column.textWidth + columnGap
        }
        return true
    }
    return image
}

extension NSColor {
    convenience init(light: UInt32, dark: UInt32) {
        self.init(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    // The dye colors, shared by the menu bar icons and the panel.
    static let cpuGlow = NSColor(light: 0xD6246A, dark: 0xFF5C93)
    static let memoryGlow = NSColor(light: 0x2F5BD0, dark: 0x7AA2FF)
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(light: light, dark: dark))
    }

    static let ramie = Color(light: 0xEDF0EA, dark: 0x1B2130)
    static let ink = Color(light: 0x1A2233, dark: 0xEDF0EA)
}

struct Panel: View {
    let accounts: [AIAccount]
    let agents: AgentMonitor
    let updater: Updater
    @StateObject private var ranking = AppRanking()

    var body: some View {
        VStack(spacing: 0) {
            AppLists(ranking: ranking)
                .padding(.vertical, 14)
            VStack(spacing: 2) {
                ForEach(accounts, id: \.ai) { AccountRow(account: $0, agents: agents) }
            }
            .padding(.bottom, 10)
            AppSettings(accounts: accounts, updater: updater)
        }
        .frame(width: 330)
        // Laid out but hidden while loading, so the panel opens at its full size and appears all at once.
        .opacity(ranking.hasLoaded ? 1 : 0)
        .accessibilityHidden(!ranking.hasLoaded)
        .overlay {
            if !ranking.hasLoaded {
                ProgressView().controlSize(.small).accessibilityLabel(localized("Measuring usage"))
            }
        }
        .animation(.easeOut(duration: 0.25), value: ranking.hasLoaded)
        .foregroundStyle(Color.ink)
        .background(Color.ramie)
        .task { await ranking.run() }
    }
}

/// Turns one reading in the menu bar on or off. Filled with the color its icon glows in.
struct MenuBarToggle: View {
    let name: String
    let color: Color
    @AppStorage private var isOn: Bool
    @State private var isPointed = false

    init(_ name: String, key: String, color: Color) {
        self.name = name
        self.color = color
        _isOn = AppStorage(wrappedValue: true, "\(key)InMenuBar")
    }

    var body: some View {
        Button { isOn.toggle() } label: {
            Text(name)
                .opacity(isOn || isPointed ? 1 : 0.7)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(RoundedRectangle(cornerRadius: 5)
                    // Still colored only when on, so a click shows its result while the pointer stays.
                    .fill(isOn ? color.opacity(isPointed ? 0.7 : 0.35) : Color.ink.opacity(isPointed ? 0.25 : 0.05)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isPointed = $0 }
        .help(isOn ? localized("Hide \(name) from the menu bar") : localized("Show \(name) in the menu bar"))
        .accessibilityLabel(localized("Show \(name) in the menu bar"))
        .accessibilityValue(isOn ? localized("On") : localized("Off"))
    }
}

/// Only while the account has something to show in the menu bar.
struct AccountToggle: View {
    @ObservedObject var account: AIAccount

    var body: some View {
        if account.hasReading {
            // Black and white is lighter here, or it would hide the text on top.
            MenuBarToggle(account.ai.name, key: "\(account.ai)",
                          color: Color(nsColor: account.ai.color).opacity(account.ai == .codex ? 0.6 : 1))
        }
    }
}

struct AppSettings: View {
    let accounts: [AIAccount]
    @ObservedObject var updater: Updater
    /// Read when the panel appears. As a default value here, it would ask the system again on every redraw.
    @State private var enabled = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                Text(localized("In menu bar"))
                Spacer()
                MenuBarToggle("CPU", key: "cpu", color: Color(nsColor: .cpuGlow))
                MenuBarToggle(localized("Memory"), key: "memory", color: Color(nsColor: .memoryGlow))
                ForEach(accounts, id: \.ai) { AccountToggle(account: $0) }
            }
            HStack {
                Toggle(localized("Launch at login"), isOn: Binding(get: { enabled }, set: set))
                    .toggleStyle(.checkbox)
                Spacer()
                Button(localized("Quit LoadGlow")) { NSApp.terminate(nil) }
                    .buttonStyle(QuietButton())
                    .keyboardShortcut("q")
            }
            HStack {
                Text(localized("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")"))
                Spacer()
                Button(updater.newVersion.map { localized("Update to \($0)") } ?? localized("Check for Updates")) { updater.check() }
                    .buttonStyle(QuietButton(isRaised: updater.newVersion != nil))
                    .disabled(!updater.canCheck)
            }
            if let problem {
                Text(problem).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, inset)
        .padding(.vertical, 9)
        // Set apart, because it is about this app and not about what it watches.
        .background(Color.ink.opacity(0.06))
        .onAppear { enabled = SMAppService.mainApp.status == .enabled }
    }

    private func set(_ on: Bool) {
        problem = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = localized("Could not change launch at login.") + " " + error.localizedDescription
        }
        let status = SMAppService.mainApp.status
        enabled = status == .enabled
        if status == .requiresApproval {
            problem = localized("Allow LoadGlow in System Settings > General > Login Items.")
        }
    }
}
