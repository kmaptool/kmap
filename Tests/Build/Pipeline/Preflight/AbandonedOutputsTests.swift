import XCTest

@testable import kmap

final class AbandonedOutputsTests: XCTestCase {
    private let old = Date().addingTimeInterval(-2 * 3600)

    private func copy(of name: String, in folder: URL, changed: Date) throws -> URL {
        Paths.ensure(folder)
        let copy = FileTools.copy(of: folder.appendingPathComponent(name))
        try FileTools.write("x", to: copy)
        try FileDates.setModified(copy, to: changed)
        return copy
    }

    func testOldCopiesGoWithTheFolderThatHoldsNothingElse() throws {
        let maps = try scratchFolder()
        let killed = maps.appendingPathComponent("2026-10-05_crimea_plain")
        let used = maps.appendingPathComponent("2026-10-04_crimea_plain")
        _ = try copy(of: "a.img", in: killed, changed: old)
        _ = try copy(of: "a.img", in: used, changed: old)
        try FileTools.write("map", to: used.appendingPathComponent("a.img"))
        AbandonedOutputs(folder: maps).sweep()
        XCTAssertFalse(FileTools.exists(killed))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: used.path), ["a.img"])
    }

    func testAFreshCopyAndWhatIsNotOfABuildStay() throws {
        let maps = try scratchFolder(), build = maps.appendingPathComponent("2026-10-05_crimea_plain")
        let empty = maps.appendingPathComponent("2026-10-06_crimea_plain")
        Paths.ensure(empty)
        let kept = [
            try copy(of: "a.img", in: build, changed: Date()),
            try copy(of: "a.img", in: maps.appendingPathComponent("photos"), changed: old), empty
        ]
        AbandonedOutputs(folder: maps).sweep()
        for entry in kept { XCTAssertTrue(FileTools.exists(entry), entry.path) }
    }

    #if !os(Windows)
    /// What is behind it is not of a build.
    func testALinkNamedAsABuildIsNotEntered() throws {
        let maps = try scratchFolder(), other = try scratchFolder()
        let copy = try copy(of: "a.img", in: other, changed: old)
        let link = maps.appendingPathComponent("2026-10-05_crimea_plain")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: other)
        AbandonedOutputs(folder: maps).sweep()
        XCTAssertTrue(FileTools.exists(copy))
    }
    #endif

    /// The date of the folder is that of its first file.
    func testABaseCampFolderIsAsNewAsItsNewestFile() throws {
        let maps = try scratchFolder(), build = maps.appendingPathComponent("2026-10-05_crimea_plain")
        let copy = FileTools.copy(of: build.appendingPathComponent("a.gmap")),
            inner = copy.appendingPathComponent("x.img")
        Paths.ensure(copy)
        try FileTools.write("x", to: inner)
        try FileDates.setModified(copy, to: old)
        AbandonedOutputs(folder: maps).sweep()
        XCTAssertTrue(FileTools.exists(inner))
        AbandonedOutputs(folder: maps).sweep(now: Date().addingTimeInterval(2 * 3600))
        XCTAssertFalse(FileTools.exists(build))
    }
}
