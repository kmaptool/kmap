import Foundation

struct MeaningLeaders {
    var meaning: [String: Int] = [:]
    /// Per tag: a stray on a chain may own a tag of it.
    var tag: [String: Int] = [:]
    /// The finest zoom of each meaning: a stroke stopping short of it is the meaning at another
    /// zoom.
    var finest: [String: Int] = [:]
    /// The zooms that the code drawing most of a meaning draws it at.
    var zooms: [String: Set<Int>] = [:]
    /// Per class: a yard is no stray of the buildings in it.
    var classed: [String: Int] = [:]
    /// Per tag of a fill, the most drawn on buildings and on open ground.
    var built: [String: Int] = [:]
    var open: [String: Int] = [:]

    init(of readings: [CodeReading]) {
        for entry in readings {
            for (bucket, meaning) in entry.buckets {
                if meaning.count > self.meaning[bucket] ?? 0 {
                    self.meaning[bucket] = meaning.count
                    zooms[bucket] = Set(DeriveThresholds.steadyZooms(meaning.resolutions).keys)
                }
                let classed = DeriveKeys.classed(bucket, meaning)
                self.classed[classed] = max(self.classed[classed] ?? 0, meaning.count)
                if let finest = meaning.resolutions.keys.max() {
                    self.finest[bucket] = max(self.finest[bucket] ?? 0, finest)
                }
                for (tag, count) in meaning.tags {
                    self.tag["\(entry.code.kind.rawValue)@\(tag)"] = max(
                        self.tag["\(entry.code.kind.rawValue)@\(tag)"] ?? 0,
                        count
                    )
                    guard entry.code.kind == .area else { continue }
                    let key = "\(entry.code.kind.rawValue)@\(tag)"
                    if meaning.isBuilt {
                        self.built[key] = max(self.built[key] ?? 0, count)
                    } else {
                        self.open[key] = max(self.open[key] ?? 0, count)
                    }
                }
            }
        }
    }

    /// The tags drawn on buildings and on open ground, where the class is a real share: 3
    /// mistagged houses do not make woods built.
    func classedTags() -> (built: Set<String>, open: Set<String>) {
        func real(_ mine: Int?, against other: Int?) -> Bool {
            let mine = mine ?? 0
            return mine >= DeriveThresholds.fewestStroke && Double(mine) >= DeriveThresholds.stray * Double(other ?? 0)
        }
        return (
            Set(built.keys.filter { real(built[$0], against: open[$0]) }),
            Set(open.keys.filter { real(open[$0], against: built[$0]) })
        )
    }
}
