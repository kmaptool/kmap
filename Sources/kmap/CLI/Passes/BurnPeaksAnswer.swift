import Foundation

struct BurnPeaksAnswer {
    private static let rejectedNameWidth = 22

    let report: BurnPeaks.Report

    func give(quiet: Bool) {
        let gains = report.gains.sorted()
        CLIOutput.result([
            "peaks": .int(report.peaks), "raised": .int(report.raised),
            "cells": .int(report.cells),
            "already": .int(report.already), "rejected": .int(report.rejected.count),
            "outside": .int(report.outside),
            "tiles": .array(report.written.map(JSONValue.string)),
            "gain": gains.isEmpty
                ? .null
                : [
                    "median": .int(gains[gains.count / 2]),
                    "mean": .double(mean(of: gains)),
                    "largest": .int(gains.last ?? 0)
                ]
        ])
        if quiet {
            CLILog.line(
                "\(report.raised) summit height(s) written into \(report.written.count)"
                    + " tile(s), \(report.rejected.count) rejected as bad OSM"
            )
        } else {
            describe(gains: gains)
        }
    }

    private func describe(gains: [Int]) {
        CLILog.line("summits with a usable height : \(report.peaks)")
        CLILog.line("  raised                     : \(report.raised)")
        CLILog.line("  cells raised               : \(report.cells)")
        CLILog.line("  already at or above `ele`  : \(report.already)")
        CLILog.line("  rejected as bad OSM        : \(report.rejected.count)")
        CLILog.line("  outside the cached tiles   : \(report.outside)")
        if !gains.isEmpty {
            CLILog.line(
                String(
                    format: "  gain: median %d m, mean %.1f m, largest %d m",
                    gains[gains.count / 2],
                    mean(of: gains),
                    gains.last ?? 0
                )
            )
        }
        CLILog.line(
            "tiles written                : "
                + (report.written.isEmpty ? "none" : report.written.joined(separator: ", "))
        )
        for item in report.rejected {
            let name = item.name.isEmpty ? "(unnamed)" : item.name
            CLILog.line(
                String(
                    format: "  rejected %-\(Self.rejectedNameWidth)@ ele %-7.0f terrain %-7@ %@",
                    String(name.prefix(Self.rejectedNameWidth)) as NSString,
                    item.ele,
                    (item.terrain.map(String.init) ?? "n/a") as NSString,
                    item.why as NSString
                )
            )
        }
    }

    private func mean(of values: [Int]) -> Double {
        Double(values.reduce(0, +)) / Double(values.count)
    }
}
