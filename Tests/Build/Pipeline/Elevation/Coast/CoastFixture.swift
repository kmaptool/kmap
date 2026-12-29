import XCTest

@testable import kmap

/// Coastline data with sea everywhere except the given grounds.
enum CoastFixture {
    /// - Parameter files: by name, the ring of land in each.
    static func pack(
        at url: URL,
        _ grounds: [CoastTile: String],
        files: [String: [(lat: Double, lon: Double)]] = [:]
    ) throws {
        guard Archive.isAvailable, let zip = ProgramSearch.which("zip") else { throw XCTSkip("no zip on this machine") }
        let tree = FileManager.default.temporaryDirectory.appendingPathComponent("coast-\(UUID().uuidString)")
        defer { FileTools.removeIfPresent(tree) }
        let folder = tree.appendingPathComponent("sea", isDirectory: true)
        Folders.ensure(folder)
        Folders.ensure(url.deletingLastPathComponent())
        try FileTools.write(
            GzipFixture.file(Array(index(grounds).utf8)),
            to: folder.appendingPathComponent("index.txt.gz")
        )
        for (name, ring) in files { try write(ring, to: folder.appendingPathComponent(name)) }
        // A smaller pack counts as an unfinished download.
        var random = SystemRandomNumberGenerator()
        let filler = Data((0..<(1 << 18)).flatMap { _ in withUnsafeBytes(of: random.next() as UInt64, Array.init) })
        try FileTools.write(filler, to: folder.appendingPathComponent("filler"))
        FileTools.removeIfPresent(url)
        let command = "cd '\(tree.path)' && '\(zip)' -qr '\(url.path)' ."
        XCTAssertEqual(ProcessProbe.exitCode("/bin/sh", ["-c", command]), 0)
    }

    private static func index(_ grounds: [CoastTile: String]) -> String {
        (-128..<128).flatMap { north in
            (-256..<256).map { east in
                "\(north << 15)_\(east << 15);\(grounds[CoastTile(north: north, east: east)] ?? "sea")\n"
            }
        }
        .joined()
    }

    private static func write(_ ring: [(lat: Double, lon: Double)], to url: URL) throws {
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(ring.enumerated().map { PBFNode(id: Int64($0 + 1), lat: $1.lat, lon: $1.lon, tags: []) })
        let refs = (1...Int64(ring.count)) + [1]
        writer.ways([
            PBFWay(id: 1, refs: refs, tags: [("natural", "sea")]),
            PBFWay(id: 2, refs: refs, tags: [("natural", "land")])
        ])
        try writer.finish()
    }
}
