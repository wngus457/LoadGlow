import AppKit

/// A stack of tokens. The more tokens an AI used in the last minute, the more of them are lit, from the bottom up.
/// Drawn for this app, and not the companies' logos, which may only be used with their permission.
enum TokenStack {
    static let count = 4
    // In a square of 24. The room above and below keeps two stacks apart when the menu bar has two rows.
    private static let margin = 1.5, height = 3.9, gap = 1.8

    /// In a single color, so it can be painted in any.
    static func icon(size: CGFloat) -> NSImage {
        // From the bottom up, each a little off the one below, like a stack made by hand.
        let tokens = [0.8, 3, 1.4, 3.2].enumerated().map { index, x in
            let y = 24 - margin - height - Double(index) * (height + gap)
            return #"<rect x="\#(x)" y="\#(y)" width="20" height="\#(height)" rx="\#(height / 2)"/>"#
        }
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">\#(tokens.joined())</svg>"#
        let image = NSImage(data: Data(svg.utf8)) ?? NSImage()
        image.size = NSSize(width: size, height: size)
        image.isTemplate = true
        return image
    }

    /// Any use lights at least one.
    static func lit(at level: Double) -> Int { Int((min(max(level, 0), 1) * Double(count)).rounded(.up)) }

    /// How much of the icon's height the lit tokens take up, ending between two of them.
    static func litHeight(at level: Double) -> Double {
        let lit = lit(at: level)
        return lit == 0 ? 0 : (margin + Double(lit) * (height + gap) - gap / 2) / 24
    }
}

extension AI {
    /// Codex is black on light and white on dark.
    var color: NSColor {
        switch self {
        case .claude: NSColor(light: 0xD97757, dark: 0xD97757)
        case .codex: NSColor(light: 0x000000, dark: 0xFFFFFF)
        }
    }

    /// For tokens that are not lit. Still in the AI's color, because both icons have the same shape.
    var restingColor: NSColor { color.withAlphaComponent(0.35) }
}
