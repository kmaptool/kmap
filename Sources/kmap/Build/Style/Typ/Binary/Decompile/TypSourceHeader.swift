import Foundation

/// The comment at the top of a decompiled TYP. An unedited style is recognised by its whole text,
/// so any change here makes every imported style look edited.
struct TypSourceHeader {
    private static let originPrefix = "; Decompiled by kmap from "
    private static let rule = "; " + String(repeating: "=", count: 74)

    let typ: TypBinary
    let origin: String?

    var lines: [String] {
        // In a page without a table, labels stay in their bytes and are read by the CodePage line.
        var out = TypEncoder.keepsBytes(codePage: typ.codePage) ? [] : [TypEncoder.codingLine]
        out += [
            Self.rule,
            "\(Self.originPrefix)\(origin ?? "a compiled TYP").",
            ";",
            "; This is a reconstruction, not the file its author wrote. A compiled TYP has",
            "; nowhere to keep comments, section order or the letters chosen for a palette,",
            "; so none of that came back. What did come back is everything the device acts",
            "; on: type codes, colours, patterns, icons, widths, label styling and the type",
            "; names in every language the file carried.",
            ";"
        ]
        out += decoded + dropped
        out.append(Self.rule)
        return out
    }

    /// A section that did not decode cleanly is kept with a mark, as it may be mostly right.
    private var decoded: [String] {
        let all = typ.all.count
        let exact = typ.exactCount
        guard exact < all else {
            return [
                "; Every one of the \(all) elements ended exactly where the next one begins,",
                "; which is the check that says the whole file was understood."
            ]
        }
        return [
            "; \(exact) of \(all) elements ended exactly where the next one begins. The",
            "; \(all - exact) that did not are marked NOT FULLY DECODED where they appear below;",
            "; their colours and labels may still be right, but nothing here guarantees it."
        ]
    }

    /// Listed, as the device draws a missing type its own way.
    private var dropped: [String] {
        let dropped = typ.all.filter { !TypDecompiler.isUsable($0) }
        guard !dropped.isEmpty else { return [] }
        return [
            ";",
            "; \(dropped.count) element(s) had nothing readable to draw with and were left out",
            "; entirely. Nothing was invented for them; the device draws those types its own way:"
        ] + Self.codes(dropped).map { "; " + $0 }
    }

    static func origin(in line: String) -> String? {
        guard line.hasPrefix(originPrefix), line.hasSuffix(".") else { return nil }
        return String(line.dropFirst(originPrefix.count).dropLast())
    }

    /// A few per line.
    private static func codes(_ elements: [TypElement]) -> [String] {
        let names = elements.sorted { ($0.kind.rawValue, $0.code) < ($1.kind.rawValue, $1.code) }
            .map { "\($0.kind.rawValue) \(TypeMeaning.hex($0.code))" }
        var out = ["  "]
        for name in names {
            if out[out.count - 1].count + name.count + 2 > 74 { out.append("  ") }
            out[out.count - 1] += name + "  "
        }
        return out
    }
}
