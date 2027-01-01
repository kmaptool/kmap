import Foundation

/// The index of the regions of Geofabrik.
final class RegionIndex: Sendable {
    typealias Request = @Sendable (URL, TimeInterval) async throws -> Data

    static let fetching: Request = { try await Fetch.data($0, timeout: $1) }

    private static let url = URL(string: "https://download.geofabrik.de/index-v1.json")!
    /// The same regions without their outlines, 6 times smaller.
    private static let briefURL = URL(string: "https://download.geofabrik.de/index-v1-nogeom.json")!
    private static let timeout: TimeInterval = 60
    private static let briefTimeout: TimeInterval = 15

    /// Loaded in a task and read by the interface.
    private let held: Locked<(tree: RegionTree, hasOutlines: Bool, revision: Int)>

    init(_ tree: RegionTree = RegionTree()) { held = Locked((tree, !tree.regions.isEmpty, 0)) }

    var regions: [String: Region] { tree.regions }
    var rootIDs: [String] { tree.rootIDs }
    /// False while there are no regions, or only their names.
    var hasOutlines: Bool { held.withLock { $0.hasOutlines } }
    /// Another number after every change of the regions.
    var revision: Int { held.withLock { $0.revision } }

    private var tree: RegionTree { held.withLock { $0.tree } }

    /// The copy on the disk, of any age, without a request. Nil where there is none, or a damaged one.
    static func kept() -> RegionIndex? { RegionIndexCache.tree().map(RegionIndex.init) }

    /// From the disk where the copy is fresh, else from the server. An older copy is in use until the
    /// server answers, and after it fails or returns no index, as the page of a proxy.
    /// - Parameter namesFirst: without any copy, a brief index is in use until the whole one comes.
    /// - Returns: whether the index is from the server.
    @discardableResult
    func load(
        forceRefresh: Bool = false,
        namesFirst: Bool = false,
        asking ask: Request = RegionIndex.fetching
    ) async throws -> Bool {
        Paths.bootstrap()
        if !forceRefresh, let kept = RegionIndexCache.freshContent(), (try? parse(kept)) != nil { return false }
        let kept = regions.isEmpty ? RegionIndexCache.tree() : nil
        if let kept { useMeanwhile(kept, hasOutlines: true) }
        if regions.isEmpty, namesFirst, let names = try? await ask(Self.briefURL, Self.briefTimeout),
            let brief = try? RegionIndexReader.tree(from: names)
        {
            useMeanwhile(brief, hasOutlines: false)
        }
        let answer: Data
        do {
            answer = try await ask(Self.url, Self.timeout)
        } catch {
            if error.isStop || Task.isCancelled { throw CancellationError() }
            if kept == nil { try useKept(for: .network(error.localizedDescription)) }
            return false
        }
        do {
            try parse(answer)
        } catch {
            if kept == nil {
                try useKept(for: error as? RegionIndexError ?? .malformed(error.localizedDescription))
            }
            return false
        }
        // The copy is replaced only by an index that reads.
        RegionIndexCache.keep(answer)
        return true
    }

    func parse(_ data: Data) throws {
        use(try RegionIndexReader.tree(from: data))
    }

    func region(_ id: String) -> Region? { regions[id] }

    /// True for the region itself too.
    func isAncestor(_ ancestor: String, of id: String) -> Bool { tree.isAncestor(ancestor, of: id) }

    /// The region and those it is in, the nearest first.
    func line(of id: String) -> [Region] { tree.line(of: id) }

    /// Region id to country id.
    func countries(of regions: [Region]) -> [String: String] {
        let tree = tree
        return Dictionary(regions.map { ($0.id, tree.country(of: $0.id)) }) { $1 }
    }

    /// Those at the root for nil.
    func children(of id: String?) -> [Region] { tree.children(of: id) }

    /// From the root down to the region, with arrows.
    func breadcrumb(_ id: String?) -> String {
        let names = id.map { line(of: $0).map(\.name) } ?? []
        return (["World"] + names.reversed()).joined(separator: " \(Glyph.arrowRight) ")
    }

    /// The best matches first.
    func search(_ query: String, limit: Int = 300) -> [Region] {
        RegionSearch.find(query, in: regions.values, limit: limit)
    }

    /// The copy of any age. Throws the error where there is none.
    private func useKept(for error: RegionIndexError) throws {
        guard let kept = RegionIndexCache.tree() else { throw error }
        use(kept)
    }

    /// Until the one of the server, which another load may have brought already.
    private func useMeanwhile(_ tree: RegionTree, hasOutlines: Bool) {
        held.withLock { if $0.tree.regions.isEmpty { $0 = (tree, hasOutlines, $0.revision + 1) } }
    }

    private func use(_ tree: RegionTree) { held.withLock { $0 = (tree, true, $0.revision + 1) } }
}
