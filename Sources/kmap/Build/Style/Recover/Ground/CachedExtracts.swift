import Foundation

struct CachedExtracts {
    let index: RegionIndex?

    static func destination(for region: Region) -> URL {
        Paths.pbfCache.appendingPathComponent("\(FileTools.slugify(region.id)).osm.pbf")
    }

    /// Through a link: macOS will not list a folder by its link's path.
    static var files: [URL] { FileTools.contents(of: FileTools.resolvingLinks(Paths.pbfCache), extension: "pbf") }

    static func holds(_ region: Region) -> Bool {
        FileTools.exists(destination(for: region))
    }

    /// Every cached extract with its ground: its region's outline where the index knows it, else
    /// its header's box. A file whose header does not read is skipped.
    func grounds() -> [(file: URL, ground: Region, known: Bool)] {
        var regions: [String: Region] = [:]
        for region in index?.regions.values.filter({ $0.pbfURL != nil }) ?? [] {
            regions[Self.destination(for: region).lastPathComponent] = region
        }
        var out: [(file: URL, ground: Region, known: Bool)] = []
        for url in Self.files {
            let reader = PBFReader(url: url)
            guard reader.opensAsAnExtract() else { continue }
            if let region = regions[url.lastPathComponent] {
                out.append((url, region, true))
                continue
            }
            guard let header = (try? reader.headerBBox()) ?? nil else { continue }
            let bbox = BBox(minLon: header.minLon, minLat: header.minLat, maxLon: header.maxLon, maxLat: header.maxLat)
            guard bbox.isValid else { continue }
            let name = url.lastPathComponent
            out.append(
                (url, Region(id: name, name: name, parentID: nil, pbfURL: nil, bbox: bbox, boxes: [bbox]), false)
            )
        }
        return out.sorted { $0.file.path < $1.file.path }
    }

    func extracts(drawnOn drawn: DrawnGround) -> [(file: URL, outline: Region?)] {
        holders(drawnOn: drawn).map { ($0.file, $0.known ? $0.ground : nil) }
    }

    func holders(drawnOn drawn: DrawnGround) -> [(file: URL, ground: Region, known: Bool)] {
        var out: [(file: URL, ground: Region, known: Bool, drawn: Double)] = []
        let shares = GroundShares(drawn: drawn)
        for cached in grounds() {
            let standing = shares.stance(of: cached.ground)
            guard cached.known ? standing.share > 0 : standing.isDrawnOn else { continue }
            out.append((cached.file, cached.ground, cached.known, standing.drawn))
        }
        // Ties by name: the order decides which extract witnesses an element first.
        return out.sorted { ($0.drawn, $1.file.path) > ($1.drawn, $0.file.path) }.map { ($0.file, $0.ground, $0.known) }
    }
}
