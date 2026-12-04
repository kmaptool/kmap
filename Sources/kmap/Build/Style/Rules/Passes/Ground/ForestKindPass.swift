import Foundation

/// Coniferous, broadleaved and mixed woods, told apart by fill and label.
struct ForestKindPass: RulePass {
    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: forest by leaf type"
        var rules = [
            marker + " ------------------------------------",
            "# A plain floor first: a GPSMAP 67 leaves a hairline of background between 2 types.",
            "\(ForestRules.wood) [0x59 resolution 18 continue]",
            "# Ahead of the stock rules, which draw any wood alike.",
            ""
        ]
        rules += ForestRules(words: words).lines(resolution: 18)

        switch try files.insert(
            rules.joined(separator: "\n"),
            marked: marker,
            beforeLineWith: "landuse=forest | landuse=wood [0x50",
            into: "polygons"
        ) {
        case .added:
            log.append("forest split by leaf type — 3 kinds")
        case .missingAnchor:
            log.warn("the stock forest rule was not found — leaf types left undrawn")
        case .leftAlone:
            break
        }
    }
}
