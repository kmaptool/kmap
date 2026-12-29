import Foundation

/// English first, as a device reads it before other languages.
struct TypSectionLabels {
    let names: [String: (english: String, russian: String)]

    func entries(_ kind: MapElementKind, _ code: Int, fallback: String) -> [String] {
        let named = names[TypeNames.key(kind, code)]
        var out = ["String=0x00,\(named?.english ?? fallback)"]
        if let russian = named?.russian { out.append("String=0x19,\(russian)") }
        return out
    }

    /// The labels of the section have the meaning of the code in its own style.
    func relabelled(_ section: String, _ kind: MapElementKind, _ code: Int, fallback: String? = nil) -> String {
        let named = names[TypeNames.key(kind, code)]
        var lines = TextLines.keepingTrailingBlank(section)
        if named != nil { lines.removeAll { Self.language(of: $0) != nil } }
        let languages = Set(lines.compactMap(Self.language))
        guard var at = lines.firstIndex(where: { TypSyntax.sets("Type", $0) }) else { return section }
        if at + 1 < lines.count, TypSyntax.sets("SubType", lines[at + 1]) { at += 1 }
        var added: [String] = []
        if !languages.contains(0), let english = named?.english ?? fallback { added.append("String=0x00,\(english)") }
        if !languages.contains(0x19), let russian = named?.russian { added.append("String=0x19,\(russian)") }
        lines.insert(contentsOf: added, at: at + 1)
        return lines.joined(separator: "\n")
    }

    func relabelled(points block: String) -> String {
        var sections: [[String]] = [[]]
        for line in block.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("[_") { sections.append([]) }
            sections[sections.count - 1].append(line)
        }
        return sections.map { lines -> String in
            let text = lines.joined(separator: "\n")
            guard lines.first?.trimmingCharacters(in: .whitespaces).lowercased() == "[_point]",
                let section = TypSource.parse(text).sections.first
            else { return text }
            return relabelled(text, .point, section.code)
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }

    /// Nil where the line is no label.
    private static func language(of line: String) -> Int? {
        guard let (key, value) = TypSyntax.entry(of: line), key.lowercased().hasPrefix("string") else { return nil }
        return TypSyntax.label(in: value).language
    }
}
