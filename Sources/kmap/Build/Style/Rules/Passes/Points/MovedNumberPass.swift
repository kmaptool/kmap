import Foundation

/// Keeps a house number that a venue has of another area out of the search of numbers: the area is
/// in it.
struct MovedNumberPass: RulePass {
    /// Such a road would lose the houses along it.
    private static let isNoRoad = [
        "highway!=*", "man_made!=pier", "man_made!=piste:halfpipe", "railway!=platform"
    ]

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: house numbers of repeated venues"
        var patched = 0
        for file in RuleFiles.drawing {
            let conditions = ["\(KmapTag.movedNumber)=yes"] + (file == "lines" ? Self.isNoRoad : [])
            let rules = """
                \(marker) -------------------------------
                # The area with the same number is in the search already.

                \(conditions.joined(separator: " & ")) { set mkgmap:numbers=false }
                """
            if try files.prepend(rules, marked: marker, to: file) { patched += 1 }
        }
        guard patched > 0 else { return }
        log.append("house numbers of repeated venues indexed once for the address search (\(patched) rule file(s))")
    }
}
