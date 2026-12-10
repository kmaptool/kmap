import Foundation

struct ElementDumper {
    let img: URL
    /// The ground of each extract, not the box around them all.
    let grounds: [ImgGround]
    /// Extended polygons and points too: a style may keep whole classes on extended codes.
    var extendedAreasAndPoints = true
    /// The zoomed-out levels, where a style may keep what it never draws up close.
    var coarserLevels = false
    var resolution: Int? = nil
    var progress: RecoverProgress? = nil

    func dump() throws -> ElementDump {
        var dump = ElementDump()
        var seen = 0
        var full = false
        let overflow = ImgReadError.malformed(img.lastPathComponent, "more vertices than 1 reading holds")
        try ImgElements(
            img: img,
            grounds: grounds,
            extendedAreasAndPoints: extendedAreasAndPoints,
            coarserLevels: coarserLevels,
            resolution: resolution
        ).read(
            tick: {
                if full { throw overflow }
                seen += 1
                if seen % 20000 == 0 {
                    try Task.checkCancellation()
                    progress?.count(seen)
                }
            },
            // A map whose tiles lie far from the ground reads no element to check cancellation on.
            tile: { try Task.checkCancellation() }
        ) { kind, type, coords, resolution in
            // Cells are counted in 32 bits: past that the rest of the map goes unread.
            guard let from = Int32(exactly: dump.cells.count), let count = Int32(exactly: coords.count),
                Int(from) + Int(count) <= Int(Int32.max)
            else {
                full = true
                return
            }
            for c in coords { dump.cells.append(GarminGrid.pack(latUnit: c.lat, lonUnit: c.lon)) }
            dump.elements.append(DumpedElement(kind: kind, type: type, from: from, count: count))
            dump.resolutions.append(Int16(clamping: resolution))
        }
        if full { throw overflow }
        return dump
    }
}
