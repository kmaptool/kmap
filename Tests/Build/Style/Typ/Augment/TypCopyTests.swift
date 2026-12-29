import XCTest

@testable import kmap

final class TypCopyTests: XCTestCase {
    private let style = URL(fileURLWithPath: "/x/style.txt")

    private func copy(_ text: String) -> TypCopy { TypCopy(Data(text.utf8)) }

    private func folder() -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("write-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        Folders.ensure(url)
        return url
    }

    func testTheCopyReadsInLineFeedsAlone() {
        let made = copy("[_id]\r\nFID=1\r\n[end]\r\n")
        XCTAssertEqual(made.text, "[_id]\nFID=1\n[end]\n")
        XCTAssertFalse(made.isNeeded, "mkgmap reads the original alike")
    }

    /// By its CodePage line mkgmap would read the label in another page.
    func testUTF8WithoutItsLineNeedsACopy() {
        XCTAssertTrue(copy("[_id]\nCodePage=1252\n[end]\n[_line]\nType=0x01\nString=0x19,Тропа\n[end]\n").isNeeded)
    }

    func testTheSectionsGoAtTheEndUnderANote() {
        var made = copy("[_id]\nFID=1\n[end]")
        made.mark(in: TypSource.parse(made.text), rules: nil)
        XCTAssertTrue(made.isNeeded)
        made.appendSections(from: style, theme: .all)
        XCTAssertTrue(made.text.hasPrefix("[_id]\nFID=1\n[end]\n"), made.text)
        XCTAssertTrue(made.text.contains("; Added by kmap for this build. Not part of style.txt;"), made.text)
        XCTAssertTrue(made.text.hasSuffix("\n[end]\n"), made.text)
        XCTAssertEqual(TypSource.parse(made.text).sections.count, MapMark.all.count)
    }

    func testNothingToAppendLeavesTheTextAlone() {
        var made = copy("[_id]\n[end]\n")
        made.appendSections(from: style, theme: .all)
        XCTAssertEqual(made.text, "[_id]\n[end]\n")
    }

    func testTheCopyIsWrittenBesideTheBuild() throws {
        let own = folder(), build = folder()
        let result = copy("[_id]\n[end]\n").written(from: own.appendingPathComponent("style.txt"), into: build)
        XCTAssertEqual(result.url, build.appendingPathComponent("style.txt"))
        XCTAssertTrue(FileTools.exists(result.url))
        XCTAssertEqual(result.added, [], "nothing was appended, so nothing was added")
        XCTAssertNil(result.refusal)
    }

    func testTheOriginalIsNeverWrittenOver() throws {
        let own = folder()
        let typ = own.appendingPathComponent("style.txt")
        try FileTools.write("[_id]\n[end]\n", to: typ)
        let result = copy("changed\n").written(from: typ, into: own)
        XCTAssertEqual(result.url, typ)
        XCTAssertNotNil(result.refusal)
        XCTAssertEqual(try String(contentsOf: typ, encoding: .utf8), "[_id]\n[end]\n")
    }
}
