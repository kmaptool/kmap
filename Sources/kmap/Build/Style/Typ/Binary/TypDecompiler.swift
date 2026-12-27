import Foundation

/// Turns a decoded TYP back into source for the TYP compiler of mkgmap. The source is a
/// reconstruction: comments, the order of sections and the letters of a palette are not in the
/// binary.
enum TypDecompiler {
    /// An element with nothing to draw is dropped: the compiler refuses a section without `Xpm`,
    /// and a type without a section is drawn by the device.
    static func isUsable(_ element: TypBinary.Element) -> Bool {
        // An icon with more colours than a palette can have is not writable as text, and is dropped
        // with the note.
        if let image = element.dayImage, isWritable(image) { return true }
        if element.bitmap != nil { return true }
        return element.colours.contains { $0 != nil }
    }

    private static func isWritable(_ image: TypBinary.PointImage) -> Bool {
        !image.palette.isEmpty && image.width > 0 && image.height > 0
    }

    /// - Parameter origin: named as the source in the header comment.
    static func source(_ typ: TypBinary, origin: String? = nil) -> String {
        var out: [String] = []
        out.append(contentsOf: preamble(typ, origin: origin))
        out.append("")
        out.append(contentsOf: identity(typ))
        out.append("")
        out.append(contentsOf: drawOrder(typ))

        for kind in [MapElementKind.polygon, .line, .point] {
            let elements = typ.elements(kind).filter(isUsable).sorted { $0.code < $1.code }
            guard !elements.isEmpty else { continue }
            out.append("")
            out.append("; " + String(repeating: "-", count: 74))
            out.append("; \(kind.rawValue)s - \(elements.count) section(s)")
            out.append("; " + String(repeating: "-", count: 74))
            for element in elements {
                out.append("")
                out.append(contentsOf: section(element))
            }
        }
        out.append("")
        return out.joined(separator: "\n")
    }

    /// The origin `source` named in this line of its header.
    static func origin(inHeaderLine line: String) -> String? {
        guard line.hasPrefix(originPrefix), line.hasSuffix(".") else { return nil }
        return String(line.dropFirst(originPrefix.count).dropLast())
    }

    // MARK: The parts that are not elements

    private static let originPrefix = "; Decompiled by kmap from "

    private static func preamble(_ typ: TypBinary, origin: String?) -> [String] {
        // Labels in a page kmap cannot read stay in its bytes, read by the CodePage line.
        var out = TypSource.keptByteForByte(codePage: typ.codePage) ? [] : ["; -*- coding: UTF-8 -*-"]
        out.append("; " + String(repeating: "=", count: 74))
        if let origin {
            out.append("\(originPrefix)\(origin).")
        } else {
            out.append("\(originPrefix)a compiled TYP.")
        }
        out.append(contentsOf: [
            ";",
            "; This is a reconstruction, not the file its author wrote. A compiled TYP has",
            "; nowhere to keep comments, section order or the letters chosen for a palette,",
            "; so none of that came back. What did come back is everything the device acts",
            "; on: type codes, colours, patterns, icons, widths, label styling and the type",
            "; names in every language the file carried.",
            ";"
        ])

        let inexact = typ.all.filter { !$0.exact }
        let dropped = typ.all.filter { !isUsable($0) }

        if inexact.isEmpty {
            out.append(
                "; Every one of the \(typ.all.count) elements ended exactly where the "
                    + "next one begins,"
            )
            out.append("; which is the check that says the whole file was understood.")
        } else {
            // A section that did not decode cleanly may be mostly right, so it is kept with a mark.
            out.append(
                "; \(typ.exactCount) of \(typ.all.count) elements ended exactly where "
                    + "the next one begins. The"
            )
            out.append(
                "; \(inexact.count) that did not are marked NOT FULLY DECODED where "
                    + "they appear below;"
            )
            out.append(
                "; their colours and labels may still be right, but nothing here "
                    + "guarantees it."
            )
        }

        if !dropped.isEmpty {
            // Named, as the device draws a missing type its own way.
            out.append(";")
            out.append(
                "; \(dropped.count) element(s) had nothing readable to draw with and "
                    + "were left out"
            )
            out.append(
                "; entirely. Nothing was invented for them; the device draws those "
                    + "types its own way:"
            )
            for line in wrapCodes(dropped) { out.append("; " + line) }
        }
        out.append("; " + String(repeating: "=", count: 74))
        return out
    }

    /// The dropped codes, a few per line.
    private static func wrapCodes(_ elements: [TypBinary.Element]) -> [String] {
        let names = elements.sorted { ($0.kind.rawValue, $0.code) < ($1.kind.rawValue, $1.code) }
            .map { "\($0.kind.rawValue) \(TypeMeaning.hex($0.code))" }
        var out: [String] = []
        var line = "  "
        for name in names {
            if line.count + name.count + 2 > 74 { out.append(line); line = "  " }
            line += name + "  "
        }
        if line.trimmingCharacters(in: .whitespaces).count > 0 { out.append(line) }
        return out
    }

    private static func identity(_ typ: TypBinary) -> [String] {
        [
            "[_id]",
            "FID=\(typ.familyID)",
            "ProductCode=\(typ.productID)",
            "CodePage=\(typ.codePage)",
            "[end]"
        ]
    }

    /// Written whole: a polygon missing from the table is not drawn.
    private static func drawOrder(_ typ: TypBinary) -> [String] {
        guard !typ.drawOrder.isEmpty else { return [] }

        // Levels are renumbered from 1: the binary has only separators between groups, and only the
        // order matters.
        let ordered = Array(Set(typ.drawOrder.map(\.level))).sorted()
        let renumbered = Dictionary(
            uniqueKeysWithValues:
                ordered.enumerated().map { ($1, $0 + 1) }
        )

        var out = ["[_drawOrder]"]
        var level = 0
        var written = Set<String>()
        for entry in typ.drawOrder.sorted(by: { ($0.level, $0.code) < ($1.level, $1.code) }) {
            let source = renumbered[entry.level] ?? entry.level
            if source != level {
                level = source
                out.append("; --- level \(level) " + String(repeating: "-", count: 50))
            }
            // 2 index entries may share a type, which the source names once.
            let line = "Type=\(hex(entry.code)),\(source)"
            guard written.insert(line).inserted else { continue }
            out.append(line)
        }
        out.append("[end]")
        out.append("")
        return out
    }

    // MARK: One element

    private static func section(_ element: TypBinary.Element) -> [String] {
        var out = [element.kind.typSection]
        out.append("Type=\(hex(element.code))")
        if !element.exact {
            out.append(
                "; NOT FULLY DECODED - this element did not end where the next one "
                    + "begins."
            )
            out.append(
                "; What follows is the best reading of it; check it against the "
                    + "device."
            )
        }
        if let english = element.labels.first(where: { $0.language == 0 })?.text,
            !english.isEmpty
        {
            out.append("; \(line(english))")
        }

        switch element.kind {
        case .point:
            if let day = element.dayImage {
                out.append(contentsOf: image(day, tag: "DayXpm"))
            }
            if let night = element.nightImage {
                out.append(contentsOf: image(night, tag: "NightXpm"))
            }
        case .line:
            if element.usesOrientation { out.append("UseOrientation=Y") }
            out.append(contentsOf: pattern(element))
            if let width = element.lineWidth {
                out.append("LineWidth=\(width)")
                // Only a real border: with it 2 colours are fill and casing, not day and night.
                if let border = element.borderWidth, border > 0 {
                    out.append("BorderWidth=\(border)")
                }
            }
        case .polygon:
            out.append(contentsOf: pattern(element))
        }

        // Empty labels are written too: the file is reconstructed, not tidied.
        for label in element.labels {
            out.append("String=\(String(format: "0x%02x", label.language)),\(line(label.text))")
        }
        // Without FontStyle the device uses its own, so it is written only where the file has one.
        if let style = element.fontStyle, style != "Default" {
            out.append("FontStyle=\(style)")
        }
        if let colour = element.dayLabelColour { out.append("DayCustomColor=\(colour)") }
        if let colour = element.nightLabelColour { out.append("NightCustomColor=\(colour)") }

        out.append("[end]")
        return out
    }

    /// A label of a damaged file may have a line break in it, which would end its entry.
    private static func line(_ label: String) -> String {
        String(label.map { $0.isNewline ? " " : $0 })
    }

    /// The `Xpm=` of a line or polygon: solid colours, or a pattern with its palette.
    private static func pattern(_ element: TypBinary.Element) -> [String] {
        // Elements with nothing to draw are dropped before.
        let colours = element.colours.isEmpty ? ["#808080"] : element.colours
        guard let bitmap = element.bitmap else {
            // Only the colours it has: in a solid Xpm the compiler counts `none` as a colour, which
            // shifts the slots after it.
            let solid = colours.compactMap { $0 }
            var out = ["Xpm=\"0 0 \(solid.count) 0\""]
            for (index, colour) in solid.enumerated() {
                out.append(paletteLine(key: key(index, width: 1), colour: colour))
            }
            return out
        }
        let width = 32
        let height = element.kind == .polygon ? 32 : element.bitmapHeight
        var out = ["Xpm=\"\(width) \(height) \(colours.count) 1\""]
        for (index, colour) in colours.enumerated() {
            out.append(paletteLine(key: key(index, width: 1), colour: colour))
        }
        // Only the first 2 keys are in the rows: the pattern is 1 bit deep, and the device uses the
        // night pair itself.
        for row in bitmap {
            out.append(
                "\""
                    + row.map { key(min($0, colours.count - 1), width: 1) }
                    .joined() + "\""
            )
        }
        return out
    }

    private static func image(_ image: TypBinary.PointImage, tag: String) -> [String] {
        let colours = image.palette
        guard isWritable(image) else { return [] }
        // An icon has up to 256 colours, more than 1 character per pixel can name.
        let keyWidth = colours.count <= XpmBlock.keyAlphabet.count ? 1 : 2

        var out = ["\(tag)=\"\(image.width) \(image.height) \(colours.count) \(keyWidth)\""]
        for (index, colour) in colours.enumerated() {
            out.append(paletteLine(key: key(index, width: keyWidth), colour: colour))
        }
        for row in image.pixels {
            out.append(
                "\""
                    + row.map { key(min($0, colours.count - 1), width: keyWidth) }
                    .joined() + "\""
            )
        }
        return out
    }

    private static func paletteLine(key: String, colour: String?) -> String {
        "\"\(key) c \(colour ?? "none")\""
    }

    /// In a fixed order, so that the same TYP gives the same text.
    private static func key(_ index: Int, width: Int) -> String {
        XpmBlock.key(index, width: width)
    }

    /// The spelling shared by the rule files, the TYP source and the reassignments.
    private static func hex(_ code: Int) -> String { TypeMeaning.hex(code) }
}
