import Foundation

/// Takes the icon at the ends of a via ferrata out. A rule aimed at another icon by hand stays.
struct FerrataEndRemoval {
    func apply(to files: RuleFiles) throws {
        try files.amend("points") { text in
            let lines = text.components(separatedBy: "\n")
            let kept = lines.filter { !$0.hasPrefix(FerrataEndPass.head) || $0.contains(RuleReassignment.mark) }
            text = kept.joined(separator: "\n")
            return kept.count < lines.count
        }
    }
}
