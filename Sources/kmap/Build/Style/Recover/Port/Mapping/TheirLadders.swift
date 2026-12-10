import Foundation

enum TheirLadders {
    /// Meaning to every number of theirs that drew it, with how much and at which zooms. A rule of
    /// ours for a whole key is answered by values no rule names.
    static func of(
        codesByTag: [String: [String: Int]],
        ourCodes: [MapElementKind: [String: Set<Int>]],
        theirZooms: [String: [Int: Int]],
        theirTyp: TypSource?,
        theirAreas: [String: [String: Double]]
    ) -> [MapElementKind: [String: [TheirRung]]] {
        var theirs: [MapElementKind: [String: [TheirRung]]] = [:]
        // What their style draws blank, kept apart: a look only where nothing else is.
        var blank: [MapElementKind: [String: [TheirRung]]] = [:]
        for (tag, drawn) in codesByTag {
            let family = tag.split(separator: "=").first.map { $0 + "=*" }
            for (key, count) in drawn where count >= PortThresholds.fewestToPort {
                guard let (kind, code) = PortKeys.read(key) else { continue }
                // A blank number must not take a rung and leave the picture below homeless. A
                // point is no rung: a blank icon is the name alone.
                var shows = true
                if let theirTyp {
                    guard let section = theirTyp.section(kind, code) else { continue }
                    shows = kind == .point || PortCoverage.draws(section)
                }
                let finest = theirZooms[key]?.keys.max() ?? GarminGrid.fullResolution
                let area = theirAreas[tag]?[key] ?? 0
                func add(_ name: String, to rungs: inout [MapElementKind: [String: [TheirRung]]]) {
                    var held = rungs[kind, default: [:]][name, default: []]
                    if let at = held.firstIndex(where: { $0.code == code }) {
                        held[at].count += count
                        held[at].area += area
                    } else {
                        held.append((code, count, finest, area))
                    }
                    rungs[kind, default: [:]][name] = held
                }
                if shows { add(tag, to: &theirs) } else { add(tag, to: &blank) }
                if let family, ourCodes[kind]?[tag] == nil {
                    if shows { add(String(family), to: &theirs) } else { add(String(family), to: &blank) }
                }
            }
        }
        // Drawn blank and nothing else: that is its look.
        for (kind, tags) in blank {
            for (tag, rungs) in tags where theirs[kind]?[tag] == nil {
                theirs[kind, default: [:]][tag] = rungs
            }
        }
        return theirs
    }
}
