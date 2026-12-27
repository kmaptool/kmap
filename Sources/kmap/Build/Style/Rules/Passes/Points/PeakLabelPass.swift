import Foundation

/// The name and the height of a peak, with a space only between the 2.
struct PeakLabelPass: RulePass {
    /// As `SummitHeightPass` leaves it.
    private static let merged = "natural=peak {name '${name|def:}${ele|def:}'} [0x6616 resolution 24]"

    func apply(to files: RuleFiles, log: Log) throws {
        let split = Self.rules(for: "natural=peak", resolution: 24)
        guard try files.replace([(Self.merged, split)], in: "points") > 0 else { return }
        // Or inc/name would label the summit by its ref alone.
        let numbered = """
            # --- kmap: heights of numbered summits
            (natural=peak | natural=volcano) & ref=* & ele=* { name '${ref} ${name} ${ele}' | '${ref} ${ele}' }
            """
        try files.insert(
            numbered,
            marked: "heights of numbered summits",
            beforeLineWith: "include 'inc/name'",
            into: "points"
        )
        log.append("summit labels split so the name and the height do not run together")
    }

    /// The first to match takes the point.
    static func rules(for condition: String, resolution: Int) -> String {
        [" & name=* & ele=* {name '${name} ${ele}'}", " & name=* {name '${name}'}", " & ele=* {name '${ele}'}", ""]
            .map { "\(condition)\($0) [0x6616 resolution \(resolution)]" }.joined(separator: "\n")
    }
}
