import XCTest

@testable import kmap

final class ContourTracingTests: ReliefTestCase {
    private var work = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        try super.setUpWithError()
        work = try scratchFolder()
        for cell in ["N44E034", "N45E035"] {
            try plant("COP1", cell, side: 21) { row, column in Int16(100 - row * 5 + column % 3) }
        }
        try outline([(34.2, 44.2), (35.6, 44.2), (35.6, 45.6), (34.2, 45.6), (34.2, 44.2)])
    }

    private func trace() async throws -> [String] {
        let build = context(workRoot: work), relief = Relief(build)
        let progress = ElevationProgress(context: build, relief: relief, extractBytes: 0)
        return try await ContourTracing(context: build, relief: relief, progress: progress).run([])
            .map(\.lastPathComponent)
    }

    func testTheFilesAreInTheOrderOfTheCells() async throws {
        let files = try await trace()
        XCTAssertEqual(files, ["contour0000.osm.pbf", "contour0003.osm.pbf"])
    }

    #if canImport(Darwin)
    /// Its heights would be of another build.
    func testAFileThatCannotBeDeletedIsNotTaken() async throws {
        let first = try await trace()
        XCTAssertEqual(first.count, 2)
        let written = FolderListing.allFiles(under: work).first { $0.lastPathComponent == "contour0003.osm.pbf" }
        let folder = try XCTUnwrap(written).deletingLastPathComponent()
        let left = folder.appendingPathComponent("contour0001.osm.pbf").path
        try FileTools.write("old", to: URL(fileURLWithPath: left))
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: left)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: left) }
        let files = try await trace()
        XCTAssertEqual(files, first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: left))
    }
    #endif
}
