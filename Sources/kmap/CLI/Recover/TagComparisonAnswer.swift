import Foundation

struct TagComparisonAnswer {
    let compared: TagComparison

    func give() -> Int32 {
        CLILog.line("")
        CLILog.line(
            "tags compared: \(compared.same + compared.different.count),"
                + " agreeing \(compared.same), differing \(compared.different.count),"
                + " undrawn by the rebuilt map \(compared.missing.count)"
        )
        for d in compared.different {
            CLILog.line(String(format: "  DIFF  %-40@ theirs %@  ours %@", d.tag as NSString, d.theirs, d.ours))
        }
        for m in compared.missing {
            CLILog.line(
                String(format: "  MISS  %-40@ theirs %@ ×%ld, ours nothing", m.tag as NSString, m.theirs, m.count)
            )
        }
        CLIOutput.result([
            "agreeing": .int(compared.same),
            "differing": .array(
                compared.different.map {
                    ["tag": .string($0.tag), "theirs": .string($0.theirs), "ours": .string($0.ours)]
                }
            ),
            "missing": .array(
                compared.missing.map {
                    ["tag": .string($0.tag), "theirs": .string($0.theirs), "count": .int($0.count)]
                }
            )
        ])
        return compared.same > 0 && compared.different.isEmpty && compared.missing.isEmpty ? 0 : CLIExit.failed
    }
}
