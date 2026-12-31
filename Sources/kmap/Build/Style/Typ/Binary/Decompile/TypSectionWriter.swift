import Foundation

/// The section of 1 decoded element.
struct TypSectionWriter {
    let element: TypElement

    var lines: [String] {
        var out = [element.kind.typSection, "Type=\(TypeMeaning.hex(element.code))"]
        if !element.exact {
            out.append("; NOT FULLY DECODED - this element did not end where the next one begins.")
            out.append("; What follows is the best reading of it; check it against the device.")
        }
        // Not the English label: a change here would make every imported style an edited one.
        if let common = element.labels.first(where: { $0.language == TypLanguage.common })?.text, !common.isEmpty {
            out.append("; \(Self.line(common))")
        }
        out += drawing + label
        out.append("[end]")
        return out
    }

    private var drawing: [String] {
        switch element.kind {
        case .point:
            return (element.dayImage.map { Self.image($0, tag: "DayXpm") } ?? [])
                + (element.nightImage.map { Self.image($0, tag: "NightXpm") } ?? [])
        case .line: return (element.usesOrientation ? ["UseOrientation=Y"] : []) + pattern + widths
        case .polygon: return pattern
        }
    }

    private var widths: [String] {
        guard let width = element.lineWidth else { return [] }
        // With a border of 0 the 2 colours would be a fill and a casing instead of day and night.
        guard let border = element.borderWidth, border > 0 else { return ["LineWidth=\(width)"] }
        return ["LineWidth=\(width)", "BorderWidth=\(border)"]
    }

    /// Empty labels too. `FontStyle` only where the file has one, else the device uses its own.
    private var label: [String] {
        var out = element.labels.map { "String=\(String(format: "0x%02x", $0.language)),\(Self.line($0.text))" }
        if let style = element.fontStyle, style != "Default" { out.append("FontStyle=\(style)") }
        if let colour = element.dayLabelColour { out.append("DayCustomColor=\(colour)") }
        if let colour = element.nightLabelColour { out.append("NightCustomColor=\(colour)") }
        return out
    }

    /// The `Xpm=` of a line or polygon.
    private var pattern: [String] {
        let colours = element.colours.isEmpty ? ["#808080"] : element.colours
        guard let bitmap = element.bitmap else {
            // Without `none`: the compiler counts it as a colour in a solid Xpm, which shifts the
            // slots after it.
            let solid = colours.compactMap { $0 }
            return ["Xpm=\"0 0 \(solid.count) 0\""] + Self.palette(solid, keyWidth: 1)
        }
        // Only the first 2 keys: a pattern is 1 bit deep, and the device uses the night pair
        // itself.
        let height = element.kind == .polygon ? 32 : element.bitmapHeight
        return ["Xpm=\"32 \(height) \(colours.count) 1\""] + Self.palette(colours, keyWidth: 1)
            + Self.rows(bitmap, colours: colours.count, keyWidth: 1)
    }

    /// False for more colours than a palette can have.
    static func isWritable(_ image: TypPointImage) -> Bool {
        !image.palette.isEmpty && image.width > 0 && image.height > 0
    }

    private static func image(_ image: TypPointImage, tag: String) -> [String] {
        guard isWritable(image) else { return [] }
        let count = image.palette.count
        let keyWidth = XpmKey.width(forColours: count)
        return ["\(tag)=\"\(image.width) \(image.height) \(count) \(keyWidth)\""]
            + palette(image.palette, keyWidth: keyWidth)
            + rows(image.pixels, colours: count, keyWidth: keyWidth)
    }

    private static func palette(_ colours: [String?], keyWidth: Int) -> [String] {
        colours.enumerated().map { "\"\(XpmKey.key($0.offset, width: keyWidth)) c \($0.element ?? "none")\"" }
    }

    private static func rows(_ pixels: [[Int]], colours: Int, keyWidth: Int) -> [String] {
        let keys = (0..<colours).map { XpmKey.key($0, width: keyWidth) }
        return pixels.map { row in "\"" + row.map { keys[min($0, colours - 1)] }.joined() + "\"" }
    }

    /// In a damaged file a label may have a line break, which would end its entry.
    private static func line(_ label: String) -> String {
        String(label.map { $0.isNewline ? " " : $0 })
    }
}
