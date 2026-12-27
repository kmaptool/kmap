import XCTest

@testable import kmap

final class ViewfinderIndexTests: XCTestCase {
    private func read(_ text: String) throws -> ViewfinderIndex? {
        let file = try scratchFolder().appendingPathComponent("index.txt")
        try FileTools.write(text, to: file)
        return ViewfinderIndex(contentsOf: file)
    }

    func testAnIndexReadsBack() throws {
        let index = ViewfinderIndex(entries: [
            "https://x/L32.zip": ["N44E033", "N44E034"], "https://x/ANT-E.zip": ["S61E060"], "https://x/SEA.zip": []
        ])
        let text = index.text(for: .oneArcSecond)
        XCTAssertTrue(text.hasPrefix("# VIEW1 index file, VERSION=2\n[https://x/ANT-E.zip]\nS61E060\n"), text)
        XCTAssertEqual(try read(text)?.entries, index.entries)
        XCTAssertTrue(text.hasSuffix("\n# 3 archives\n"), text)
        XCTAssertTrue(index.text(for: .threeArcSeconds).hasPrefix("# VIEW3 index file, VERSION=4\n"))
    }

    /// By it no archive would have anything.
    func testAnIndexWithoutArchivesIsNone() throws {
        XCTAssertNil(try read("# VIEW1 index file, VERSION=2\n\n"))
        XCTAssertNil(ViewfinderIndex(contentsOf: try scratchFolder().appendingPathComponent("absent.txt")))
    }

    func testTheArchivesOfACellAreInTheSameOrderEachTime() {
        let index = ViewfinderIndex(entries: [
            "https://x/L32.zip": ["N44E033"], "https://x/A32.zip": ["N44E033"], "https://x/Z99.zip": ["N10E010"]
        ])
        XCTAssertEqual(
            index.archives(of: cell(44, 33)).map(\.absoluteString),
            ["https://x/A32.zip", "https://x/L32.zip"]
        )
        XCTAssertEqual(index.archives(of: cell(-60, 0)), [])
    }

    func testAnArchiveThatIsNoAddressIsLeftOut() throws {
        XCTAssertEqual(
            try read("[dem3/L36.zip]\nN44E034\n[https://x/L37.zip]\nN44E035\n")?.entries,
            [
                "https://x/L37.zip": ["N44E035"]
            ]
        )
        XCTAssertNil(try read("[dem3/L36.zip]\nN44E034\n"), "it is read from the page again")
    }

    /// Each build has read the index before the other corrects it.
    func testTheCorrectionsOf2BuildsAreBothKept() throws {
        let source = ViewfinderDEM.threeArcSeconds, a = "https://x/A32.zip", b = "https://x/B32.zip"
        Paths.ensure(Paths.hgtCache)
        defer { FileTools.removeIfPresent(source.indexFile) }
        var first = ViewfinderIndex(entries: [a: ["N10E010", "N10E011"], b: ["N20E010", "N20E011"]])
        try first.save(for: source)
        var second = first
        first.correct(a, to: ["N10E011"], for: source)
        second.correct(b, to: [], for: source)
        let kept = ViewfinderIndex(contentsOf: source.indexFile)
        XCTAssertEqual(kept?.entries, [a: ["N10E011"], b: []])
        XCTAssertEqual(second.entries, kept?.entries)
    }

    /// The archives of the rest would be taken for sea.
    func testAPageCutShortGivesNoIndex() throws {
        let page = try XCTUnwrap(URL(string: "https://x/map.htm"))
        let area = "<area coords=\"900,400,905,405\" href=\"A.zip\">"
        let whole = Data("<html><map>\(area)</map></html>".utf8), empty = Data("<html></html>".utf8)
        XCTAssertEqual(ViewfinderIndex(coverage: whole, at: page)?.entries, ["https://x/A.zip": ["N09E000"]])
        XCTAssertNil(ViewfinderIndex(coverage: Data("<html><map>\(area)".utf8), at: page))
        XCTAssertNil(ViewfinderIndex(coverage: empty, at: page))
    }

    func testAnIndexCutShortIsNotWhole() throws {
        let text = ViewfinderIndex(entries: ["https://x/A.zip": ["N10E010"], "https://x/B.zip": ["N20E010"]])
            .text(for: .threeArcSeconds)
        XCTAssertEqual(try read(text)?.isWhole, true)
        XCTAssertEqual(try read(text + "\n")?.isWhole, true)
        let rows = text.split(separator: "\n").map(String.init)
        for count in 2..<rows.count {
            XCTAssertEqual(try read(rows.prefix(count).joined(separator: "\n"))?.isWhole, false, "\(count)")
        }
        XCTAssertEqual(
            try read(text.replacingOccurrences(of: "[https://x/A.zip]\nN10E010\n", with: ""))?.isWhole,
            false
        )
    }

    func testAnIndexCutShortIsNotTakenOver() throws {
        let source = ViewfinderDEM.threeArcSeconds, archive = "https://x/A32.zip"
        Paths.ensure(Paths.hgtCache)
        defer { FileTools.removeIfPresent(source.indexFile) }
        try FileTools.write("[https://x/B.zip]\nN20E010\n", to: source.indexFile)
        var index = ViewfinderIndex(entries: [archive: ["N10E010"]])
        index.refresh(from: source)
        XCTAssertEqual(index.entries, [archive: ["N10E010"]])
        index.correct(archive, to: [], for: source)
        XCTAssertEqual(ViewfinderIndex(contentsOf: source.indexFile)?.entries, [archive: []])
        XCTAssertEqual(ViewfinderIndex(contentsOf: source.indexFile)?.isWhole, true)
    }

    /// Or the archives cut off would be taken for sea.
    func testACorrectionMakesNoIndexWhole() throws {
        let source = ViewfinderDEM.threeArcSeconds, archive = "https://x/A32.zip"
        Paths.ensure(Paths.hgtCache)
        defer { FileTools.removeIfPresent(source.indexFile) }
        try FileTools.write("[\(archive)]\nN10E010\n", to: source.indexFile)
        var index = try XCTUnwrap(ViewfinderIndex(contentsOf: source.indexFile))
        index.correct(archive, to: ["N10E011"], for: source)
        let kept = ViewfinderIndex(contentsOf: source.indexFile)
        XCTAssertEqual(kept?.entries, [archive: ["N10E011"]])
        XCTAssertEqual(kept?.isWhole, false)
    }
}
