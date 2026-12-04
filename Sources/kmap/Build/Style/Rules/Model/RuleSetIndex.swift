import Foundation

/// The rules of a style by the type code each emits.
struct RuleSetIndex {
    private(set) var byKind: [MapElementKind: [Int: TypeMeaning]] = [:]

    var isEmpty: Bool { byKind.values.allSatisfy(\.isEmpty) }

    func meaning(_ kind: MapElementKind, _ code: Int) -> TypeMeaning? {
        byKind[kind]?[code]
    }

    func codes(_ kind: MapElementKind) -> Set<Int> {
        Set((byKind[kind] ?? [:]).keys)
    }

    /// - Returns: nil without rule files, as before the first build.
    static func read(styleDirectory: URL) -> RuleSetIndex? {
        var index = RuleSetIndex()
        var readAnything = false

        for kind in MapElementKind.allCases {
            let url = styleDirectory.appendingPathComponent(kind.ruleFile)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            readAnything = true

            index.byKind[kind] = [:]
            for (code, rules) in TypeRuleReader.rules(in: text, includeRoot: styleDirectory) {
                let tags = ConditionTags.distilled(from: rules.map(\.condition))
                index.byKind[kind]?[code] = TypeMeaning(kind: kind, code: code, rules: rules, tags: tags)
            }
        }
        return readAnything ? index : nil
    }
}
