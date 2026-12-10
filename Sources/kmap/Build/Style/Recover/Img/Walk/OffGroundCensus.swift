import Foundation

/// Every detail-level subdivision with elements off all `grounds`, with its count per code: what
/// the run did not see. Unreadable tiles and subdivisions are left out.
struct OffGroundCensus {
    let img: URL
    let grounds: [ImgGround]
    let stop: StopFlag

    func tallies() throws -> [SubdivisionTally] {
        let directory = ImgContainer.directory(of: img)
        let tiles = directory.filter { $0.ext.uppercased() == "TRE" }
        let drawings = Dictionary(
            directory.filter { $0.ext.uppercased() == "RGN" }.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let tallies = Lanes.map(tiles.count) { at -> [SubdivisionTally] in
            guard !stop.isRaised, let rgn = drawings[tiles[at].name],
                let treData = ImgContainer.read(tiles[at], from: img),
                let tree = try? SubdivisionTree(treData, tile: tiles[at].name),
                let rgnData = ImgContainer.read(rgn, from: img),
                let region = try? RgnReader(rgnData, tile: tiles[at].name)
            else { return [] }
            var out: [SubdivisionTally] = []
            for division in tree.subdivisions where division.level == 0 {
                if stop.isRaised { return [] }
                // Only a subdivision near the ground holds what the run read; one held whole was
                // read whole.
                let near = grounds.contains { division.near($0) }
                let reach = near ? division.reach(on: grounds) : (whole: false, asked: [])
                if reach.whole { continue }
                var codes: [Int: Int] = [:]
                let read: Void? = try? region.read(division, extendedAreasAndPoints: true, tile: tiles[at].name) {
                    kind,
                    type,
                    coords in
                    if coords.contains(where: { c in reach.asked.contains { $0.contains(c) } }) { return }
                    codes[Evidence.slot(kind, type), default: 0] += 1
                }
                if read != nil, !codes.isEmpty { out.append(SubdivisionTally(box: division.box, codes: codes)) }
            }
            return out
        }
        if stop.isRaised { throw CancellationError() }
        return tallies.flatMap { $0 }
    }
}
