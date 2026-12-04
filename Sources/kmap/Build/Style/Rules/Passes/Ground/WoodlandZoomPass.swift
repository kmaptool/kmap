import Foundation

struct WoodlandZoomPass: RulePass {
    private static let rules = [
        "landuse=forest | landuse=wood [0x50 resolution ", "natural=wood [0x50 resolution ",
        "natural=scrub [0x4f resolution "
    ]

    func apply(to files: RuleFiles, log: Log) throws {
        guard files.text("polygons") != nil else { return }
        guard try files.replace(Self.rules.map { ($0 + "20]", $0 + "18]") }, in: "polygons") > 0 else {
            log.warn("woodland rules have changed in this mkgmap — left at their own zoom")
            return
        }
        log.append("woodland drawn from resolution 18, as the rest of the landcover is")
    }
}
