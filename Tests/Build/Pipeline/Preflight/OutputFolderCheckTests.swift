import XCTest

@testable import kmap

final class OutputFolderCheckTests: XCTestCase {
    func testAFolderThatCannotBeMadeStopsTheBuild() throws {
        let folder = try scratchFolder(), file = folder.appendingPathComponent("file")
        try FileTools.write("", to: file)
        XCTAssertThrowsError(try OutputFolderCheck(folder: file.appendingPathComponent("maps")).run()) {
            guard case BuildError.outputFolderUnwritable = $0 else { return XCTFail("\($0)") }
        }
        for maps in [folder.appendingPathComponent("new/maps"), folder] {
            XCTAssertNoThrow(try OutputFolderCheck(folder: maps).run())
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["file"], "no trace")
        }
    }

    #if canImport(Darwin)
    func testAFolderThatTakesNoFilesInItsFoldersStopsTheBuild() throws {
        let folder = try scratchFolder()
        func chmod(_ arguments: [String]) throws {
            let process = try Process.run(URL(fileURLWithPath: "/bin/chmod"), arguments: arguments + [folder.path])
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
        }
        try chmod(["+a", "everyone deny add_file,directory_inherit"])
        defer { try? chmod(["-N"]) }
        XCTAssertThrowsError(try OutputFolderCheck(folder: folder).run())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    /// As the root of a Windows disk, which takes folders but no files.
    func testAFolderThatTakesOnlyFoldersIsTaken() throws {
        let folder = try scratchFolder()
        func chmod(_ arguments: [String]) throws {
            let process = try Process.run(URL(fileURLWithPath: "/bin/chmod"), arguments: arguments + [folder.path])
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
        }
        try chmod(["+a", "everyone deny add_file"])
        defer { try? chmod(["-N"]) }
        XCTAssertThrowsError(try FileTools.write("", to: folder.appendingPathComponent("file")))
        XCTAssertNoThrow(try OutputFolderCheck(folder: folder.appendingPathComponent("maps")).run())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }
    #endif

    func testALinkThatLeadsNowhereStopsTheBuild() throws {
        let folder = try scratchFolder(), link = folder.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.appendingPathComponent("gone"))
        XCTAssertThrowsError(try OutputFolderCheck(folder: link).run())
    }
}
