import Foundation

struct DEMCostAnswer {
    let regions: [Region]
    let sources: String
    let cells: Int
    let estimates: [ElevationCost.Estimate]
    let seconds: Double

    private var total: Int64? {
        guard estimates.allSatisfy({ $0.wanted == 0 || $0.bytes != nil }) else { return nil }
        return estimates.reduce(Int64(0)) { $0 + max(0, $1.bytes ?? 0) }
    }

    /// Returns 1 where no source could be weighed.
    func give() -> Int32 {
        CLILog.line("\(regions.map(\.name).joined(separator: " + ")): \(cells) cell(s) after the outline trim")
        for e in estimates { CLILog.line(describe(e)) }
        if let total, estimates.filter({ ($0.bytes ?? 0) > 0 }).count > 1 {
            CLILog.line("\(Fmt.bytes(total)) to download in all")
        }
        CLIOutput.result([
            "regions": .array(regions.map { .string($0.id) }),
            "sources": .string(sources),
            "cells": .int(cells),
            "totalBytes": total.map { .int(Int($0)) } ?? .null,
            "estimates": .array(estimates.map(estimateAsData)),
            "seconds": .double(seconds)
        ])
        return estimates.contains { $0.wanted == 0 || $0.bytes != nil } ? 0 : CLIExit.failed
    }

    private func describe(_ e: ElevationCost.Estimate) -> String {
        var line = "\(e.source): "
        if e.cached > 0 { line += "\(e.cached) cached · " }
        if e.wanted == 0 {
            line += "nothing to fetch — cached or already covered"
        } else if let bytes = e.bytes, bytes > 0 {
            line += "about \(Fmt.bytes(bytes)) — "
            line += e.archives > 0 ? "\(e.archives) zone archive(s)" : "\(e.published) tile(s)"
            line += e.exact ? ", exact size" : ", estimated from \(e.sampled)"
            if let note = e.note { line += " · \(note)" }
        } else if e.bytes == 0 {
            line += e.note ?? "nothing to fetch"
        } else {
            line += e.note ?? "\(e.wanted) cell(s), unmeasured"
        }
        return line
    }

    private func estimateAsData(_ e: ElevationCost.Estimate) -> JSONValue {
        var fields: [String: JSONValue] = [
            "source": .string(e.source),
            "cells": .int(e.cells),
            "cached": .int(e.cached),
            "wanted": .int(e.wanted),
            "published": .int(e.published),
            "exact": .bool(e.exact),
            "sampled": .int(e.sampled),
            "archives": .int(e.archives)
        ]
        fields["bytes"] = e.bytes.map { .int(Int($0)) } ?? .null
        if let note = e.note { fields["note"] = .string(note) }
        return .object(fields)
    }
}
