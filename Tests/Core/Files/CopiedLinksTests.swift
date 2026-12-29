import XCTest

@testable import kmap

#if !os(Windows)
final class CopiedLinksTests: XCTestCase {
    /// A copy of a folder with `own`, `inc/` and these links beside a file `common`.
    private func copy(links: [String: String]) throws -> URL {
        let directory = try scratchFolder()
        let folder = directory.appendingPathComponent("style", isDirectory: true)
        Folders.ensure(folder.appendingPathComponent("inc"))
        try FileTools.write("common", to: directory.appendingPathComponent("common"))
        try FileTools.write("own", to: folder.appendingPathComponent("own"))
        for (name, target) in links {
            try FileManager.default.createSymbolicLink(
                atPath: folder.appendingPathComponent(name).path,
                withDestinationPath: target
            )
        }
        let copy = try scratchFolder().appendingPathComponent("a/b/copy", isDirectory: true)
        Folders.ensure(copy.deletingLastPathComponent())
        try FileTools.copy(folder, to: copy)
        return copy
    }

    private func target(_ name: String, in copy: URL) throws -> String {
        try FileManager.default.destinationOfSymbolicLink(atPath: copy.appendingPathComponent(name).path)
    }

    func testALinkOutOfTheFolderLeadsToTheSamePlace() throws {
        let copy = try copy(links: [
            "lines": "../common", "inc/deep": "../../common", "inc/chain": "../lines", "back": "../style/own"
        ])
        for name in ["lines", "inc/deep", "inc/chain"] {
            XCTAssertEqual(try String(contentsOf: copy.appendingPathComponent(name), encoding: .utf8), "common", name)
        }
        XCTAssertEqual(try String(contentsOf: copy.appendingPathComponent("back"), encoding: .utf8), "own")
    }

    func testOthersAreLeftAsTheyAre() throws {
        let links = ["near": "own", "self": ".", "inc/up": "..", "inc/near": "../own", "lost": "../no", "far": "/no"]
        let copy = try copy(links: links)
        for (name, wanted) in links { XCTAssertEqual(try target(name, in: copy), wanted, name) }
    }

    /// By its text it leads to `a/common`, by the link `up` out of the folder.
    func testALinkThroughAnotherLinkLeadsToTheSamePlace() throws {
        let copy = try copy(links: ["inc/up": "../inc", "around": "inc/up/../own", "far": "inc/up/../../common"])
        XCTAssertEqual(try String(contentsOf: copy.appendingPathComponent("around"), encoding: .utf8), "own")
        XCTAssertEqual(try target("around", in: copy), "inc/up/../own")
        XCTAssertEqual(try String(contentsOf: copy.appendingPathComponent("far"), encoding: .utf8), "common")
    }

    func testAFolderClosedForWritingIsCopiedWithItsRights() throws {
        let directory = try scratchFolder(), folder = directory.appendingPathComponent("style/inc")
        Folders.ensure(folder)
        try FileTools.write("common", to: directory.appendingPathComponent("common"))
        try FileManager.default.createSymbolicLink(
            atPath: folder.appendingPathComponent("lines").path,
            withDestinationPath: "../../common"
        )
        let copy = try scratchFolder().appendingPathComponent("a/copy")
        Folders.ensure(copy.deletingLastPathComponent())
        let closed = [folder, copy.appendingPathComponent("inc")]
        func set(_ rights: Int, _ url: URL) throws {
            try FileManager.default.setAttributes([.posixPermissions: rights], ofItemAtPath: url.path)
        }
        try set(0o555, folder)
        addTeardownBlock { for url in closed { try? set(0o755, url) } }
        try FileTools.copy(directory.appendingPathComponent("style"), to: copy)
        let lines = copy.appendingPathComponent("inc/lines")
        XCTAssertEqual(try String(contentsOf: lines, encoding: .utf8), "common")
        let rights = try FileManager.default.attributesOfItem(atPath: closed[1].path)[.posixPermissions] as? Int
        XCTAssertEqual(rights, 0o555)
    }
}
#endif
