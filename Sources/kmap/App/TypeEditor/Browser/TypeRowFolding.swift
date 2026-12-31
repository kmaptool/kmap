import Foundation

/// The rows of the type browser with every run of anonymous codes folded. An anonymous code has no
/// rule, no section in the TYP and no meaning in the Garmin standard.
struct TypeRowFolding {
    /// The last code of the run and its length.
    typealias Span = (last: Int, count: Int)

    private static let leastRun = 3

    let rows: [StyleTypeRow]
    /// By the first code of the run.
    let spans: [Int: Span]

    /// - Parameter expanded: a run with one of these codes is not folded.
    static func fold(_ all: [StyleTypeRow], kind: MapElementKind, expanded: Set<Int>) -> TypeRowFolding {
        var out: [StyleTypeRow] = []
        var spans: [Int: Span] = [:]
        var rest = all[...]
        while let first = rest.first {
            let run = rest.prefix { isAnonymous($0, kind: kind) }
            if let last = run.last, run.count >= leastRun, !run.contains(where: { expanded.contains($0.code) }) {
                out.append(first)
                spans[first.code] = (last.code, run.count)
            } else {
                out += run.isEmpty ? [first] : run
            }
            rest = rest.dropFirst(max(1, run.count))
        }
        return TypeRowFolding(rows: out, spans: spans)
    }

    private static func isAnonymous(_ row: StyleTypeRow, kind: MapElementKind) -> Bool {
        !row.isStyled && !row.isEmitted && GarminStandard.meaning(kind, row.code, russian: false) == nil
    }
}
