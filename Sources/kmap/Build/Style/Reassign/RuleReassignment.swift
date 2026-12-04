import Foundation

struct RuleReassignment: Equatable {
    /// Tells a number a person chose from one kmap moved.
    static let mark = "# kmap: was "

    let file: String

    /// As the file has it, on 2 lines where the type is on its own: the substitution matches exact
    /// text.
    let raw: String

    let fromCode: Int
    let toCode: Int
    let note: String

    var oldLines: [String] { raw.components(separatedBy: "\n") }

    var newLines: [String] {
        var lines = oldLines
        guard let index = lines.lastIndex(where: { $0.contains(Self.bracket(fromCode)) })
        else { return lines }
        lines[index] = lines[index].replacingOccurrences(
            of: Self.bracket(fromCode),
            with: Self.bracket(toCode)
        )
        if !note.isEmpty { lines[index] += "  # kmap: \(note)" }
        return lines
    }

    /// `[0x2f06`: the number alone would match a resolution too.
    private static func bracket(_ code: Int) -> String { "[" + TypeMeaning.hex(code) }
}
