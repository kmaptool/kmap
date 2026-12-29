import Foundation

/// The numbers that the rules of a style draw.
enum RuleNumbers {
    /// Without the marks of kmap: a mark on one of these would be drawn on every object with it.
    static func inUse(_ kind: MapElementKind, by rules: URL?) -> Set<Int> {
        guard let file = rules?.appendingPathComponent(kind.ruleFile),
            let text = try? String(contentsOf: file, encoding: .utf8)
        else { return [] }
        let own = text.components(separatedBy: "\n").lazy.filter { !MapMark.isDrawn(by: $0) }
        return Set(own.compactMap { RuleText.code(of: $0, kind: kind) })
    }
}
