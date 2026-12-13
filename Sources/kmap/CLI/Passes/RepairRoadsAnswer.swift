import Foundation

struct RepairRoadsAnswer {
    let out: String
    let tally: PBFRewriter.Tally
    let seconds: Double

    func give() {
        CLILog.line(
            "blocks copied \(tally.copied), rebuilt \(tally.rebuilt);"
                + " added \(tally.addedNodes) node(s) and \(tally.addedWays) link(s)"
        )
        CLILog.line(String(format: "done in %.1f s", seconds))
        CLIOutput.result([
            "out": .string(out),
            "blocksCopied": .int(tally.copied),
            "blocksRebuilt": .int(tally.rebuilt),
            "addedNodes": .int(tally.addedNodes),
            "addedWays": .int(tally.addedWays),
            "seconds": .double(seconds)
        ])
    }
}
