import Foundation

/// The bus stop above the platform: a stop can be both, and a style can draw them apart.
struct BusStopPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let moved = try files.amend("points") { text in
            var lines = text.components(separatedBy: "\n")
            guard let stop = lines.firstIndex(where: { $0.hasPrefix("highway=bus_stop | railway=tram_stop [") }),
                let platform = lines.firstIndex(where: { $0.hasPrefix("public_transport=platform & (mkgmap:line2poi") }
                ),
                platform < stop
            else { return false }
            lines.insert(lines.remove(at: stop), at: platform)
            text = lines.joined(separator: "\n")
            return true
        }
        if moved { log.append("bus stops read before platforms, so a borrowed look can tell them apart") }
    }
}
