import SwiftUI

let inset: CGFloat = 14
let rowHeight: CGFloat = 30

/// Dye soaking into the cloth from the left. Rows blur into one outline, and heavier use reaches further and is deeper.
struct Stain: View {
    /// One value from 0 to 1 for each row.
    let shares: [Double]
    let color: Color
    var reach: CGFloat = 250
    /// Lower for black and white, which would hide the text on top.
    var depth = 1.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Starts outside the panel, so the blur does not fade the left edge.
    private let overhang: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shares.indices, id: \.self) { row in
                let share = shares[row]
                Rectangle()
                    .fill(LinearGradient(stops: [.init(color: color, location: 0.35), .init(color: color.opacity(0), location: 1)],
                                         startPoint: .leading, endPoint: .trailing))
                    .opacity(share > 0 ? (0.25 + 0.35 * share) * depth : 0)
                    .frame(width: overhang + reach * share, height: rowHeight)
            }
        }
        .blur(radius: 9)
        .offset(x: -overhang)
        .frame(width: 0, alignment: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: shares)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Quiet until needed: faint at rest, clearer when its row is pointed at, solid under the pointer.
struct QuietButton: ButtonStyle {
    var isRaised = false
    /// For actions that lose something, such as unsaved work.
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, isRaised: isRaised, isDestructive: isDestructive)
    }

    private struct Face: View {
        let configuration: Configuration
        let isRaised: Bool
        let isDestructive: Bool
        @State private var isPointed = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            let solid = isDestructive ? Color(nsColor: .cpuGlow) : Color.ink
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isPointed ? Color.ramie : Color.ink.opacity(isRaised || isDestructive ? 1 : 0.7))
                .padding(.horizontal, 9)
                .frame(height: 21)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(solid.opacity(isPointed ? 1 : isDestructive ? 0.35 : isRaised ? 0.18 : 0.07)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: isFocused ? 2 : 0))
                .opacity(configuration.isPressed ? 0.7 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 6))
                .onHover { isPointed = $0 }
        }
    }
}

extension View {
    /// Shows which row the pointer is on.
    func rowHighlight(_ isPointed: Bool) -> some View {
        background(RoundedRectangle(cornerRadius: 7).fill(Color.ink.opacity(isPointed ? 0.08 : 0)).padding(.horizontal, 6))
    }
}
