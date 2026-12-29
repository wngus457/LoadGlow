import AppKit

extension AI {
    /// Drawn for this app: a speech bubble for Claude and a terminal window for Codex. Not the companies' logos, whose
    /// rules forbid recoloring them. In a single color, so it follows the menu bar and text color.
    func icon(size: CGFloat) -> NSImage {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill-rule="evenodd" d="\#(iconPath)"/></svg>"#
        let image = NSImage(data: Data(svg.utf8)) ?? NSImage()
        image.size = NSSize(width: size, height: size)
        image.isTemplate = true
        return image
    }

    /// Codex is black on light and white on dark.
    var color: NSColor {
        switch self {
        case .claude: NSColor(light: 0xD97757, dark: 0xD97757)
        case .codex: NSColor(light: 0x000000, dark: 0xFFFFFF)
        }
    }

    /// Codex rests dimmed, because its own color would not stand out from the usual icon color.
    var restingColor: NSColor { self == .codex ? .labelColor.withAlphaComponent(0.4) : .labelColor }

    // The outline first, then the shapes cut out of it.
    private var iconPath: String {
        switch self {
        case .claude: """
            M6 2h12a4.5 4.5 0 0 1 4.5 4.5v7a4.5 4.5 0 0 1-4.5 4.5h-5.5l-5.5 4.5v-4.5h-1a4.5 4.5 0 0 1-4.5-4.5v-7a4.5 4.5 0 0 1 4.5-4.5z\
            M6.5 6.6h11v2.1h-11z M6.5 11.3h7v2.1h-7z
            """
        case .codex: """
            M5 3h14a4 4 0 0 1 4 4v10a4 4 0 0 1-4 4h-14a4 4 0 0 1-4-4v-10a4 4 0 0 1 4-4z\
            M5 8.7l1.6-1.6 4.9 4.9-4.9 4.9-1.6-1.6 3.3-3.3z M12.5 14.7h6.5v2.2h-6.5z
            """
        }
    }
}
