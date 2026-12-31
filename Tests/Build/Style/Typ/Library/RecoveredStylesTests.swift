import XCTest

@testable import kmap

final class RecoveredStylesTests: XCTestCase {
    private let recovered = "[_id]\nFID=6324\nProductCode=1\nCodePage=1252\n[end]\n"
    private var folder = URL(fileURLWithPath: "/")
    private var styles = RecoveredStyles()

    override func setUpWithError() throws {
        folder = try scratchFolder()
        styles = RecoveredStyles(library: folder.appendingPathComponent("library", isDirectory: true))
    }

    private func map(_ family: Int) throws -> URL {
        var body = ImgFixture.typBody(family: family, product: 1, extra: 0x20)
        // The length of a valid header.
        body[0] = 0x5B
        let map = folder.appendingPathComponent("map-\(family).img")
        try FileTools.move(ImgFixture.container([("M", "TYP", body)], into: folder), to: map)
        return map
    }

    private func take(_ map: URL) throws -> URL { try TypImport.take(at: map, into: styles.library).url }

    private func names() -> [String] { TypLibrary.contents(in: styles.library).map(\.lastPathComponent) }

    private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    private func append(_ line: String, to url: URL) throws { try FileTools.write(text(url) + line, to: url) }

    func testAStyleWithoutEditsIsWrittenOver() throws {
        let typ = try take(map(6324))
        XCTAssertFalse(styles.isEdited(typ), "as imported")
        XCTAssertEqual(try styles.save(recovered, to: typ), typ)
        XCTAssertFalse(styles.isEdited(typ), "as recovered")
        XCTAssertEqual(try styles.save(recovered + "; better\n", to: typ), typ)
        XCTAssertEqual(try text(typ), recovered + "; better\n")
        XCTAssertEqual(names(), [typ.lastPathComponent])
    }

    func testAnEditedStyleIsKeptAndTheRecoveredOneIsNew() throws {
        let map = try map(6324), typ = try take(map)
        TypImportLog.record(from: map, to: typ, note: "", in: styles.library)
        for start in ["as imported", "as recovered"] {
            if start == "as recovered" { _ = try styles.save(recovered, to: typ) }
            let before = try text(typ)
            // 1 comment is an edit too.
            try append("; mine\n", to: typ)
            XCTAssertTrue(styles.isEdited(typ), start)
            let new = try styles.save(recovered, to: typ)
            XCTAssertNotEqual(new, typ, start)
            XCTAssertEqual(try text(typ), before + "; mine\n", start)
            XCTAssertEqual(try text(new), recovered, start)
            XCTAssertNotNil(TypKeptFiles.original(of: new, library: styles.library), start)
            XCTAssertEqual(TypImportLog.source(of: new, library: styles.library)?.path, map.path, start)
            try FileTools.write(before, to: typ)
            XCTAssertFalse(styles.isEdited(typ), "the edit is undone")
        }
        XCTAssertEqual(names().count, 3)
    }

    /// The next recovery of the map replaces its own result.
    func testAMapFindsItsStyleWithoutEditsFirst() throws {
        let map = try map(6324), typ = try take(map)
        _ = try take(self.map(6325))
        XCTAssertNil(try styles.style(ofMap: self.map(6326)))
        XCTAssertEqual(styles.style(ofMap: map)?.lastPathComponent, typ.lastPathComponent)
        try append("; mine\n", to: typ)
        XCTAssertEqual(styles.style(ofMap: map)?.lastPathComponent, typ.lastPathComponent, "the only one")
        let new = try styles.save(recovered, to: typ)
        XCTAssertEqual(styles.style(ofMap: map)?.lastPathComponent, new.lastPathComponent)
        XCTAssertEqual(try styles.save(recovered, to: new), new)
        XCTAssertEqual(names().count, 3)
    }

    func testAListOfAnOlderKmapGoesOnlyWithItsStyle() throws {
        let typ = try take(map(6324)), sheets = TypKeptFiles.sheetsDirectory(in: styles.library)
        Folders.ensure(sheets)
        let sheet = sheets.appendingPathComponent(typ.lastPathComponent), before = try text(typ)
        try FileTools.write("sheet", to: sheet)
        try append("; mine\n", to: typ)
        _ = try styles.save(recovered, to: typ)
        XCTAssertTrue(FileTools.exists(sheet))
        try FileTools.write(before, to: typ)
        _ = try styles.save(recovered, to: typ)
        XCTAssertFalse(FileTools.exists(sheet))
    }

    func testNothingIsWrittenOutsideTheLibrary() throws {
        let outside = folder.appendingPathComponent("a.txt")
        try FileTools.write("mine", to: outside)
        XCTAssertThrowsError(try styles.save(recovered, to: outside))
        XCTAssertEqual(try text(outside), "mine")
        XCTAssertEqual(names(), [])
    }

    /// Its text may be edited.
    func testAStyleThatDoesNotReadIsNotWrittenOver() throws {
        let typ = try take(map(6324)), before = try text(typ)
        try close(typ) {
            XCTAssertTrue(styles.isEdited(typ))
            let new = try styles.save(recovered, to: typ)
            XCTAssertNotEqual(new, typ)
            XCTAssertEqual(try text(new), recovered)
            XCTAssertThrowsError(try TypLibrary.save(recovered, to: typ, library: styles.library))
        }
        XCTAssertEqual(try text(typ), before)
        XCTAssertEqual(names().count, 2)
        XCTAssertFalse(styles.isEdited(styles.library.appendingPathComponent("no-such.txt")))
    }

    func testALogThatDoesNotReadIsNotWrittenOver() throws {
        let typ = try take(map(6324)), log = styles.library.appendingPathComponent("recovered.log")
        _ = try styles.save(recovered, to: typ)
        let before = try text(log)
        try close(log) { _ = try styles.save(recovered + "; better\n", to: typ) }
        XCTAssertEqual(try text(log), before)
    }

    private func close(_ file: URL, _ body: () throws -> Void) throws {
        func allow(_ rights: Int) throws {
            try FileManager.default.setAttributes([.posixPermissions: rights], ofItemAtPath: file.path)
        }
        try allow(0)
        defer { try? allow(0o644) }
        // As on Windows, and for root.
        try XCTSkipIf((try? Data(contentsOf: file)) != nil, "the file cannot be closed here")
        try body()
    }

    /// 1 byte that is not UTF-8 hides neither the other marks nor the next ones.
    func testADamagedLogStillKnowsItsStyles() throws {
        let typ = try take(map(6324)), log = styles.library.appendingPathComponent("recovered.log")
        _ = try styles.save(recovered, to: typ)
        let damaged = try Data(contentsOf: log) + [0xFF]
        try FileTools.write(damaged, to: log)
        for text in [recovered + "; better\n", recovered + "; best\n"] {
            XCTAssertEqual(try styles.save(text, to: typ), typ)
        }
        XCTAssertEqual(names(), [typ.lastPathComponent])
        XCTAssertTrue(try Data(contentsOf: log).starts(with: damaged))
    }
}
