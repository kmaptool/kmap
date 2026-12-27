import XCTest

@testable import kmap

final class ViewfinderUnpackTests: ReliefTestCase {
    private let source = ViewfinderDEM.threeArcSeconds
    private var unpacked = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        try super.setUpWithError()
        unpacked = try scratchFolder().appendingPathComponent("L37")
        Paths.ensure(unpacked)
        Paths.ensure(source.cacheDirectory)
    }

    private func write(_ byte: UInt8, _ name: String, size: Int? = nil) throws {
        let data = Data(repeating: byte, count: size ?? source.grid.bytes)
        try FileTools.write(data, to: unpacked.appendingPathComponent(name))
    }

    private func land() throws -> (names: [String], refused: Int) {
        var refused = 0
        let names = try ViewfinderUnpack.land(unpacked.deletingLastPathComponent(), for: source) { _ in refused += 1 }
        return (names, refused)
    }

    private func first(_ cell: DegreeCell) throws -> UInt8? { try Data(contentsOf: source.cachedTile(cell)).first }

    func testATileInTheCacheStays() throws {
        try write(9, "n44e033.hgt")
        try write(9, "N44E035.HGT")
        try plant("VIEW3", ["N44E035"])
        let (names, refused) = try land()
        XCTAssertEqual(names, ["N44E033", "N44E035"], "the archive has both")
        XCTAssertEqual(refused, 0)
        XCTAssertEqual(try first(cell(44, 33)), 9)
        XCTAssertEqual(try first(cell(44, 35)), UInt8(ascii: "V"))
    }

    /// Of another size, or of no cell.
    func testWhatIsNoTileIsLeftOut() throws {
        try write(9, "N44E034.hgt", size: 1000)
        try write(9, "N44E035.hgt")
        for name in ["N44E036 (1).hgt", "N4E03.hgt", "N95E034.hgt", "readme.txt"] { try write(9, name) }
        try FileTools.write(Data("cut".utf8), to: source.cachedTile(cell(44, 35)))
        let (names, refused) = try land()
        XCTAssertEqual(names, ["N44E034", "N44E035"], "the archive has a file for both")
        XCTAssertEqual(refused, 4)
        XCTAssertEqual(FileTools.contents(of: source.cacheDirectory).map(\.lastPathComponent), ["N44E035.hgt"])
        XCTAssertTrue(source.has(cell(44, 35)), "in place of the one cut short")
    }

    /// Counted as unpacked, its cell would be taken for open sea.
    func testATileThatDoesNotMoveIsAnErrorAfterTheOthers() throws {
        for name in ["N44E033.hgt", "N44E034.hgt", "N44E035.hgt"] { try write(9, name) }
        let taken = source.cachedTile(cell(44, 34)), kept = taken.appendingPathComponent("kept")
        try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: true)
        try FileTools.write(Data(count: 1), to: kept)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: taken.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: taken.path) }
        try XCTSkipIf((try? FileManager.default.removeItem(at: kept)) != nil)
        XCTAssertThrowsError(try land())
        XCTAssertTrue(source.has(cell(44, 33)) && source.has(cell(44, 35)))
    }

    #if !os(Windows)
    /// The next source would find it full too.
    func testAFullDiskIsNoFailureOfTheArchive() async throws {
        let unzip = try scratchFolder().appendingPathComponent("unzip")
        for (code, isFull) in [(50, true), (9, false)] {
            try FileTools.write("#!/bin/sh\nexit \(code)\n", to: unzip)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: unzip.path)
            do {
                let unpacked = try await ViewfinderUnpack(
                    unpacked,
                    for: source,
                    with: Archive(tool: .unzip, path: unzip.path),
                    runner: ProcessRunner()
                ) { _ in }
                XCTAssertEqual(unpacked.stopCode, Int32(code))
                XCTAssertFalse(isFull)
            } catch {
                XCTAssertTrue(isFull && FileTools.isOutOfSpace(error), "\(error)")
            }
        }
    }
    #endif

    /// Of 2 archives with the same tiles, unpacked at once.
    func testATileLandedMeanwhileIsNoTrouble() throws {
        let source = source, names = (0..<6).map { "N4\($0)E033.hgt" }
        let folders = try (0..<2).map { _ -> URL in
            let folder = try scratchFolder().appendingPathComponent("L37")
            Paths.ensure(folder)
            for name in names {
                try FileTools.write(Data(count: source.grid.bytes), to: folder.appendingPathComponent(name))
            }
            return folder
        }
        let landed = Locked<[Int]>([])
        DispatchQueue.concurrentPerform(iterations: 2) { at in
            let tiles = try? ViewfinderUnpack.land(folders[at], for: source) { _ in }
            landed.withLock { $0.append(tiles?.count ?? -1) }
        }
        XCTAssertEqual(landed.withLock { $0 }, [6, 6])
    }
}
