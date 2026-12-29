import Foundation

/// A decoded TYP as source for the compiler of mkgmap. Comments, the order of sections and the
/// letters of a palette are not in the binary.
enum TypDecompiler {
    /// False for an element with nothing to draw: the compiler refuses a section without `Xpm`.
    static func isUsable(_ element: TypElement) -> Bool {
        if let image = element.dayImage, TypSectionWriter.isWritable(image) { return true }
        if element.bitmap != nil { return true }
        return element.colours.contains { $0 != nil }
    }

    /// - Parameter origin: named as the source in the header comment.
    static func source(_ typ: TypBinary, origin: String? = nil) -> String {
        var out = TypSourceHeader(typ: typ, origin: origin).lines + [""] + identity(typ) + [""] + drawOrder(typ)
        let rule = "; " + String(repeating: "-", count: 74)
        for kind in [MapElementKind.polygon, .line, .point] {
            let elements = typ.elements(kind).filter(isUsable).sorted { $0.code < $1.code }
            guard !elements.isEmpty else { continue }
            out += ["", rule, "; \(kind.rawValue)s - \(elements.count) section(s)", rule]
            for element in elements { out += [""] + TypSectionWriter(element: element).lines }
        }
        out.append("")
        return out.joined(separator: "\n")
    }

    private static func identity(_ typ: TypBinary) -> [String] {
        ["[_id]", "FID=\(typ.familyID)", "ProductCode=\(typ.productID)", "CodePage=\(typ.codePage)", "[end]"]
    }

    /// Written whole: a polygon missing from the table is not drawn.
    private static func drawOrder(_ typ: TypBinary) -> [String] {
        guard !typ.drawOrder.isEmpty else { return [] }

        // Renumbered from 1: the binary has only separators between levels.
        let ordered = Array(Set(typ.drawOrder.map(\.level))).sorted()
        let renumbered = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1, $0 + 1) })

        var out = ["[_drawOrder]"]
        var level = 0
        var written = Set<String>()
        for entry in typ.drawOrder.sorted(by: { ($0.level, $0.code) < ($1.level, $1.code) }) {
            let source = renumbered[entry.level] ?? entry.level
            if source != level {
                level = source
                out.append("; --- level \(level) " + String(repeating: "-", count: 50))
            }
            // Several index entries may have 1 type.
            let line = "Type=\(TypeMeaning.hex(entry.code)),\(source)"
            guard written.insert(line).inserted else { continue }
            out.append(line)
        }
        return out + ["[end]", ""]
    }
}
