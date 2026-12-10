import Foundation

/// A ground per extract, clipped to the frame and cut to its region's outline where known. A frame
/// across 180 deg gives 2; a header with no box is measured from the nodes.
struct ExtractGrounds {
    let extracts: [(file: URL, outline: Region?)]
    let frame: BBox
    /// Named by hand: an extract beside the map is an error.
    let named: Bool
    let log: Log

    func measured() throws -> (grounds: [ImgGround], holders: [Region], wholeFrame: Bool) {
        var grounds: [ImgGround] = []
        var holders: [Region] = []
        for (extract, outline) in extracts {
            let reader = PBFReader(url: extract)
            var box = ((try? reader.headerBBox()) ?? nil).map {
                BBox(
                    minLon: $0.minLon,
                    minLat: $0.minLat,
                    maxLon: $0.maxLon,
                    maxLat: $0.maxLat
                )
            }
            if box == nil {
                log.step(
                    "\(extract.lastPathComponent) carries no bounding box in its"
                        + " header — reading its nodes for one"
                )
                do {
                    guard let measured = try reader.nodeBounds() else { continue }
                    box = measured
                    log.append("its own nodes lie in \(measured.display)")
                } catch {
                    log.warn(
                        "\(extract.lastPathComponent) cannot be read for its bounds,"
                            + " so the whole frame is searched — this takes longer"
                    )
                    return (frame.sidesOf180.map { ImgGround($0) }, [], true)
                }
            }
            let within = frame.sidesOf180.compactMap { box?.intersection($0) }.filter(\.isValid)
            guard !within.isEmpty else {
                if named { throw RecoveryTrouble.extractMissesMap(extract, frame) }
                continue
            }
            grounds += within.map { ImgGround($0, outline: outline) }
            if let outline {
                holders.append(outline)
            } else {
                let name = extract.lastPathComponent
                holders += within.map {
                    Region(id: name, name: name, parentID: nil, pbfURL: nil, bbox: $0, boxes: [$0])
                }
            }
        }
        return (grounds, holders, false)
    }
}
