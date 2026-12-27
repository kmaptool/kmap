import Foundation

/// OSM `description` in an address field, shown when an object is opened. In Russian first on a
/// Russian map alone, as elsewhere it would be question marks.
struct DescriptionPass: RulePass {
    private static let marker = "# --- kmap: descriptions"

    let carrier: BuildRecipe.DescriptionCarrier
    let cyrillic: Bool

    func apply(to files: RuleFiles, log: Log) throws {
        guard let field = carrier.tag else { return }
        var patched = 0
        for file in RuleFiles.drawing where try files.prepend(fieldRules(field), marked: Self.marker, to: file) {
            patched += 1
        }
        guard patched > 0 else { return }
        log.append("descriptions written to \(field) (\(patched) rule file(s))")
    }

    /// Actions alone, so the rules below still draw the object.
    private func fieldRules(_ field: String) -> String {
        """
        \(Self.marker) -------------------------------------------------
        # The OSM description in a field of the card. The map does not draw it.

        \(DescriptionRules.text(cyrillic: cyrillic) { "set \(field)='${\($0)}'" })
        """
    }
}
