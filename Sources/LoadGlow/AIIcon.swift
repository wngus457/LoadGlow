import AppKit

extension AI {
    /// Drawn for this app: the same spark, held by an open orb for Claude and by code brackets for Codex. Not the
    /// companies' logos, whose rules forbid recoloring them. In a single color, so it follows the menu bar and text color.
    func icon(size: CGFloat) -> NSImage {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="\#(iconPath)"/></svg>"#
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

    // The holder first, then the spark inside it.
    private var iconPath: String {
        switch self {
        case .claude: """
            M23.49 10.39A11.6 11.6 0 1 1 13.61 0.51A1.5 1.5 0 0 1 13.2 3.48A8.6 8.6 0 1 0 20.52 10.8A1.5 1.5 0 0 1 23.49 10.39z\
            M12 5Q13.68 10.32 19 12Q13.68 13.68 12 19Q10.32 13.68 5 12Q10.32 10.32 12 5z
            """
        case .codex: """
            M8.8 3.6 L5.4 3.6 L0.3 12 L5.4 20.4 L8.8 20.4 L3.7 12zM15.2 3.6 L18.6 3.6 L23.7 12 L18.6 20.4 L15.2 20.4 L20.3 12z\
            M12 4.6Q13.49 10.22 18.2 12Q13.49 13.78 12 19.4Q10.51 13.78 5.8 12Q10.51 10.22 12 4.6z
            """
        }
    }
}
