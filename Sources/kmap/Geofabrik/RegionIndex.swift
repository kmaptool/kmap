import Foundation

/// The parsed Geofabrik region tree, cached on disk.
final class RegionIndex: Sendable {
    private struct Tables {
        var regions: [String: Region] = [:]
        var rootIDs: [String] = []
    }

    /// Loaded off the main actor and read on it, so the 2 tables change together under a lock.
    private let tables = Locked(Tables())

    var regions: [String: Region] { tables.withLock { $0.regions } }
    var rootIDs: [String] { tables.withLock { $0.rootIDs } }

    private func install(_ parsed: (regions: [String: Region], roots: [String])) {
        tables.withLock { $0 = Tables(regions: parsed.regions, rootIDs: parsed.roots) }
    }

    private static let indexURL = URL(string: "https://download.geofabrik.de/index-v1.json")!
    /// An older cached index is downloaded again.
    private static let maxCacheAge: TimeInterval = 7 * .day
    private static let indexTimeout: TimeInterval = 60

    enum LoadError: Error, LocalizedError {
        case network(String)
        case malformed(String)

        var errorDescription: String? {
            switch self {
            case .network(let m): return t("Could not fetch the Geofabrik index: %@", m)
            case .malformed(let m):
                return t("Geofabrik index is not in the expected format: %@", m)
            }
        }
    }

    // MARK: Loading

    /// By its date. One in the future does not count.
    static func isFresh(_ cached: URL, now: Date = Date()) -> Bool {
        FileTools.modified(of: cached).map { (0..<maxCacheAge).contains(now.timeIntervalSince($0)) } ?? false
    }

    /// The cached JSON if fresh, else downloaded and cached. `fetched` is false for a stale copy
    /// used without an answer of the server.
    private static func fetchIndexData(
        forceRefresh: Bool,
        asking ask: (URL, TimeInterval) async throws -> Data
    ) async throws -> (data: Data, fetched: Bool) {
        Paths.bootstrap()
        let cached = Paths.indexCache
        if !forceRefresh, isFresh(cached),
            let data = try? Data(contentsOf: cached), data.count > 1024
        {
            return (data, false)
        }

        do {
            return (try await ask(indexURL, indexTimeout), true)
        } catch {
            if error.isStop || Task.isCancelled { throw CancellationError() }
            // A stale cache is better than a failure, a damaged one is not.
            if let data = try? Data(contentsOf: cached), (try? tables(from: data)) != nil { return (data, false) }
            throw LoadError.network(error.localizedDescription)
        }
    }

    /// The cached index, however old, without a request. Nil where there is none or it does not
    /// read.
    static func kept() -> RegionIndex? {
        guard let data = try? Data(contentsOf: Paths.indexCache), let tables = try? tables(from: data)
        else { return nil }
        let index = RegionIndex()
        index.install(tables)
        return index
    }

    /// - Returns: whether the index is of the server, not the cached copy.
    @discardableResult
    func load(
        forceRefresh: Bool = false,
        asking ask: (URL, TimeInterval) async throws -> Data = { try await Fetch.data($0, timeout: $1) }
    ) async throws -> Bool {
        let (data, fetched) = try await RegionIndex.fetchIndexData(forceRefresh: forceRefresh, asking: ask)
        // Parsed off the calling thread, as it takes long.
        let read: (tables: (regions: [String: Region], roots: [String]), stale: Bool)
        do {
            read = try RegionIndex.tables(from: data, fetched: fetched) { try? Data(contentsOf: Paths.indexCache) }
        } catch {
            // Fresh by its date, and damaged.
            guard !fetched, !forceRefresh else { throw error }
            return try await load(forceRefresh: true, asking: ask)
        }
        install(read.tables)
        // Cached only once it reads as an index: anything else would replace the good copy for a
        // whole cache period.
        if fetched && !read.stale { try? FileTools.write(data, to: Paths.indexCache) }
        return fetched && !read.stale
    }

    /// From `data`, or from the cached copy where the server sent something else, as the page of a
    /// proxy.
    static func tables(
        from data: Data,
        fetched: Bool,
        kept: () -> Data?
    ) throws -> (tables: (regions: [String: Region], roots: [String]), stale: Bool) {
        do {
            return (try tables(from: data), false)
        } catch {
            if fetched, let old = kept(), let tables = try? tables(from: old) { return (tables, true) }
            if let error = error as? LoadError { throw error }
            throw LoadError.malformed(error.localizedDescription)
        }
    }

    // MARK: Parsing

    /// The name without HTML: tags become a space, common entities their characters, and runs of
    /// whitespace 1 space.
    static func plainName(_ raw: String) -> String {
        var out = ""
        var insideTag = false
        for ch in raw {
            switch ch {
            case "<": insideTag = true
            case ">": insideTag = false; out.append(" ")
            default: if !insideTag { out.append(ch) }
            }
        }
        for (entity, character) in [
            ("&amp;", "&"), ("&nbsp;", " "), ("&quot;", "\""),
            ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">")
        ] {
            out = out.replacingOccurrences(of: entity, with: character)
        }
        return out.split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func parse(_ data: Data) throws {
        install(try RegionIndex.tables(from: data))
    }

    static func tables(from data: Data) throws -> (regions: [String: Region], roots: [String]) {
        let root = try JSONSerialization.jsonObject(with: data)
        guard let dict = root as? [String: Any],
            let features = dict["features"] as? [[String: Any]]
        else {
            throw LoadError.malformed("no features array")
        }

        var parsed: [String: Region] = [:]
        for feature in features {
            guard let props = feature["properties"] as? [String: Any],
                let id = props["id"] as? String,
                let rawName = props["name"] as? String
            else { continue }
            let name = RegionIndex.plainName(rawName)

            let parent = props["parent"] as? String
            var pbf: URL? = nil
            if let urls = props["urls"] as? [String: Any],
                let pbfString = urls["pbf"] as? String
            {
                pbf = URL(string: pbfString)
            }

            var boxes: [BBox] = []
            var rings: [[(lon: Double, lat: Double)]] = []
            if let geometry = feature["geometry"] as? [String: Any],
                let coords = geometry["coordinates"]
            {
                RegionIndex.walkRings(coords, into: &boxes, rings: &rings)
            }
            var box = BBox.empty
            for b in boxes {
                box.extend(lon: b.minLon, lat: b.minLat)
                box.extend(lon: b.maxLon, lat: b.maxLat)
            }

            parsed[id] = Region(
                id: id,
                name: name,
                parentID: parent,
                pbfURL: pbf,
                bbox: box.isValid ? box : .empty,
                boxes: boxes,
                rings: rings
            )
        }

        for (id, region) in parsed {
            guard let parentID = region.parentID, parsed[parentID] != nil else { continue }
            parsed[parentID]?.childIDs.append(id)
        }
        // A copy, as the dictionary changes while the names are sorted.
        let names = parsed.mapValues(\.name)
        for id in parsed.keys where !(parsed[id]?.childIDs.isEmpty ?? true) {
            parsed[id]?.childIDs.sort { (names[$0] ?? $0) < (names[$1] ?? $1) }
        }

        let roots = parsed.values
            .filter { region in
                guard let parent = region.parentID else { return true }
                return parsed[parent] == nil
            }
            .sorted { $0.name < $1.name }
            .map(\.id)

        guard !parsed.isEmpty, !roots.isEmpty else {
            throw LoadError.malformed("parsed \(parsed.count) regions, \(roots.count) roots")
        }

        return (parsed, roots)
    }

    /// Goes down the coordinates of GeoJSON, deeper in a MultiPolygon than in a Polygon, to each
    /// ring. A box per ring, as 1 box over a region across 180 deg would span the globe.
    private static func walkRings(
        _ node: Any,
        into boxes: inout [BBox],
        rings: inout [[(lon: Double, lat: Double)]]
    ) {
        guard let array = node as? [Any], !array.isEmpty else { return }
        if point(array) != nil { return }
        if let first = array[0] as? [Any], point(first) != nil {
            var box = BBox.empty
            var ring: [(lon: Double, lat: Double)] = []
            ring.reserveCapacity(array.count)
            for element in array {
                guard let pair = element as? [Any], let p = point(pair), abs(p.lon) <= 180, abs(p.lat) <= 90
                else { continue }
                box.extend(lon: p.lon, lat: p.lat)
                ring.append(p)
            }
            if box.isValid {
                boxes.append(box)
                rings.append(ring)
            }
            return
        }
        for child in array { walkRings(child, into: &boxes, rings: &rings) }
    }

    /// Of any number type that JSONSerialization gives.
    private static func point(_ array: [Any]) -> (lon: Double, lat: Double)? {
        guard array.count >= 2, !(array[0] is NSArray) else { return nil }
        if let lon = array[0] as? Double, let lat = array[1] as? Double { return (lon, lat) }
        if let lon = array[0] as? NSNumber, let lat = array[1] as? NSNumber {
            return (lon.doubleValue, lat.doubleValue)
        }
        return nil
    }

    // MARK: Queries

    func region(_ id: String) -> Region? { regions[id] }

    /// True for the region itself too.
    func isAncestor(_ ancestor: String, of id: String) -> Bool {
        var cursor: String? = id
        var hops = 0
        while let current = cursor, hops < 12 {
            if current == ancestor { return true }
            cursor = regions[current]?.parentID
            hops += 1
        }
        return false
    }

    func children(of id: String?) -> [Region] {
        let ids = id.flatMap { regions[$0]?.childIDs } ?? rootIDs
        return ids.compactMap { regions[$0] }
    }

    /// From the root down to the region, with arrows.
    func breadcrumb(_ id: String?) -> String {
        guard let id else { return "World" }
        var parts: [String] = []
        var cursor: String? = id
        var guardCount = 0
        while let current = cursor, let region = regions[current], guardCount < 16 {
            parts.append(region.name)
            cursor = region.parentID
            guardCount += 1
        }
        return (["World"] + parts.reversed()).joined(separator: " \(Glyph.arrowRight) ")
    }

    /// By a part of the name or the id, in any case, best matches first.
    func search(_ query: String, limit: Int = 300) -> [Region] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        var scored: [(Int, Region)] = []
        for region in regions.values {
            let name = region.name.lowercased()
            // The offset is in the string that matched: an index of 1 string is not valid in the
            // other.
            var offset: Int
            if let range = name.range(of: q) {
                offset = name.distance(from: name.startIndex, to: range.lowerBound)
            } else {
                let id = region.id.lowercased()
                guard let range = id.range(of: q) else { continue }
                // As if 20 characters later: hits on a name usually come first.
                offset = id.distance(from: id.startIndex, to: range.lowerBound) + 20
            }
            // An early hit first, then a shorter name. Without an extract, as if 50 characters later.
            let score = offset * 100 + name.count + (region.pbfURL == nil ? 5000 : 0)
            scored.append((score, region))
        }
        return scored.sorted { $0.0 == $1.0 ? $0.1.name < $1.1.name : $0.0 < $1.0 }
            .prefix(limit)
            .map(\.1)
    }
}
