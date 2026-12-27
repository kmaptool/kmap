import Foundation

/// The stop above the platforms: a stop can be both, and a tram stop is no halt of trains.
struct BusStopPass: RulePass {
    private static let platforms = ["(railway=platform | (public_transport=platform", "public_transport=platform & ("]

    func apply(to files: RuleFiles, log: Log) throws {
        let moved = try files.amend("points") { text in
            var lines = text.components(separatedBy: "\n")
            guard let stop = lines.firstIndex(where: { $0.hasPrefix("highway=bus_stop | railway=tram_stop [") }),
                let platform = lines.firstIndex(where: { line in Self.platforms.contains { line.hasPrefix($0) } }),
                platform < stop
            else { return false }
            lines.insert(lines.remove(at: stop), at: platform)
            text = lines.joined(separator: "\n")
            return true
        }
        if moved { log.append("bus stops read before platforms, so a borrowed look can tell them apart") }
    }
}
