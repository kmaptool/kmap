import Foundation

/// A plain twin for each road, as the cursor of a receiver picks a plain line before a road. The
/// road stays on the finest level.
struct RoadTwins {
    let finest: Int
    /// By road number: the tags whose twin is another road's.
    var borrowing: [Int: [(tag: String, as: Int)]] = [:]

    /// - Parameter choose: from the roads and the line numbers in use to a twin for each road.
    /// - Returns: the rules split.
    @discardableResult
    func apply(to files: RuleFiles, choose: (_ roads: Set<Int>, _ taken: Set<Int>) -> [Int: Int]) throws -> Int {
        guard let text = files.text("lines") else { return 0 }
        let lines = TextLines.keepingTrailingBlank(text)
        guard let scan = RoadTwinScan(lines: lines, finest: finest, root: files.directory), !scan.twinnable.isEmpty
        else { return 0 }
        let twins = choose(scan.twinnable, scan.taken).filter { scan.twinnable.contains($0.key) }
        guard !twins.isEmpty else { return 0 }
        let (out, split) = scan.split(lines, twins: twins, borrowing: borrowing, finest: finest)
        guard split > 0 else { return 0 }
        try files.write(out.joined(separator: "\n"), to: "lines")
        return split
    }
}
