import Foundation

/// The volcano icon for active ones; the rest are drawn as peaks.
struct VolcanoPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let edits = [22, 24].map { resolution in
            (
                "natural=volcano [0x2c0c resolution \(resolution)]",
                "natural=volcano & volcano:status=active [0x2c0c resolution \(resolution)]\n"
                    + PeakLabelPass.rules(for: "natural=volcano", resolution: resolution)
            )
        }
        guard try files.replace(edits, in: "points") > 0 else { return }
        log.append("the volcano badge reserved for active volcanoes")
    }
}
