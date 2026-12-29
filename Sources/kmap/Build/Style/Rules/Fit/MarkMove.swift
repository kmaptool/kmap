import Foundation

/// Moves the rules of the marks of kmap where a borrowed style draws their first numbers.
struct MarkMove {
    let moves: [MapElementKind: [Int: Int]]

    func apply(to files: RuleFiles) throws -> Int {
        var moved = 0
        for (kind, numbers) in moves {
            try files.amend(kind.ruleFile) { text in
                let before = moved
                text = text.components(separatedBy: "\n").flatMap { line -> [String] in
                    guard MapMark.isDrawn(by: line), let from = RuleText.code(of: line),
                        let to = numbers[from]
                    else { return [line] }
                    moved += 1
                    return Self.moved(line, from: from, to: to)
                }.joined(separator: "\n")
                return moved > before
            }
        }
        return moved
    }

    /// A road moved to a number that does not route keeps the old one, with the mark as a line over
    /// it.
    private static func moved(_ line: String, from: Int, to: Int) -> [String] {
        let mark = line.replacingOccurrences(of: "[\(TypeMeaning.hex(from)) ", with: "[\(TypeMeaning.hex(to)) ")
        guard line.contains("road_class="), !TypMarks.routableLines.contains(to) else { return [mark] }
        let road = line.contains(" continue") ? line : line.replacingOccurrences(of: "]", with: " continue]")
        let plain = mark.replacingOccurrences(of: " road_(class|speed)=[0-9]+", with: "", options: .regularExpression)
        return [road, plain]
    }
}
