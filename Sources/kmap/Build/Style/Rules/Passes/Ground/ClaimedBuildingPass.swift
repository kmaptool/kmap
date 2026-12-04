import Foundation

/// A layer for a building that another rule draws first, as a shop. Seen only where a palette
/// paints it.
struct ClaimedBuildingPass: RulePass {
    static let code = 0x36

    private static let marker = "# --- kmap: buildings another rule claims"

    private static let stockRule = "building=* & building!=no [0x13"

    func apply(to files: RuleFiles, log: Log) throws {
        var missing = false
        let added = try files.amend("polygons", unlessMarked: Self.marker) { text in
            guard let rule = Self.rule(for: text) else {
                missing = true
                return false
            }
            let block =
                "\(Self.marker) ---------------------\n"
                + "# A layer over the area the rule below draws: `continue`, so that rule still fires.\n"
                + rule
            RuleText.insert(block, at: text.startIndex, in: &text)
            return true
        }
        if missing {
            log.warn("the stock building rule was not found - buildings another rule claims keep its look")
        } else if added {
            log.append("buildings another rule claims given a layer of their own")
        }
    }

    static func claimingKeys(in files: RuleFiles) -> Set<String> {
        guard let text = files.text("polygons"),
            let rule = text.split(separator: "\n").first(where: {
                $0.hasPrefix("building=*") && $0.contains("[\(TypeMeaning.hex(code)) ")
            }), let open = rule.firstIndex(of: "(")
        else { return [] }
        return Set(String(rule[open...]).allMatches("[a-z_:]+=\\*").map { String($0.dropLast(2)) })
    }

    /// A building with a key some rule above draws by. Nil where there is none.
    static func rule(for polygons: String) -> String? {
        guard let stock = polygons.range(of: "\n" + stockRule) else { return nil }
        var keys: Set<String> = []
        for line in polygons[..<stock.lowerBound].split(separator: "\n") {
            guard !line.hasPrefix("#"), let type = line.range(of: "[0x"),
                !line[type.lowerBound...].contains(" continue")
            else { continue }
            let condition = line[..<type.lowerBound]
                .replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
                .replacingOccurrences(of: "[a-z_:]+!=[^ )]+", with: "", options: .regularExpression)
            let tested = condition.allMatches("[a-z_:]+[=~]").map { String($0.dropLast()) }
            // In a chain the first term is the subject, and the rest narrow it.
            let subjects = condition.contains("&") ? Array(tested.prefix(1)) : tested
            keys.formUnion(subjects.filter { $0 != "building" && !$0.contains(":") })
        }
        guard !keys.isEmpty else { return nil }
        let any = keys.sorted().map { $0 + "=*" }.joined(separator: " | ")
        return "building=* & building!=no & (\(any))"
            + " [\(TypeMeaning.hex(code)) resolution 24 continue]"
    }
}
