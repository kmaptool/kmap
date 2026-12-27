import Foundation

/// "table tennis, billiards", not "table_tennis;billiards". In Russian where the iD editor has a
/// word.
struct SportLabelPass: RulePass {
    static let spelled = "${sport|subst:\"_=> \"|subst:\";=>, \"}"

    let cyrillic: Bool

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: sport values in words"
        let words = cyrillic ? WordList.rows(of: StyleAssets.russianSports) : []
        let rules =
            words.map { "sport=\($0.key) { set kmap:sport='\($0.value)' }" }
            + [
                "sport=* & kmap:sport!=* { set kmap:sport='\(Self.spelled)' }",
                // Or the label would be "Tennis (Tennis)".
                "kmap:sport=${name} { delete kmap:sport }"
            ]
        let block =
            marker + " ---------------------------\n"
            + "# First, as the labels below read kmap:sport. The Russian names are from the preset\n"
            + "# schema of the iD editor (ISC); see Assets/sport-ru.txt.\n\n"
            + rules.joined(separator: "\n")
        var changed = 0
        for file in RuleFiles.drawing {
            let added = try files.amend(file, unlessMarked: marker) { text in
                guard RuleText.replace([("${sport}", "${kmap:sport}")], in: &text) > 0 else { return false }
                RuleText.insert(block, at: text.startIndex, in: &text)
                return true
            }
            if added { changed += 1 }
        }
        if changed > 0 { log.append("sport values said in words in \(changed) rule file(s)") }
    }
}
