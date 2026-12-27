import XCTest

@testable import kmap

final class HGTSeamRecordTests: XCTestCase {
    private let here = cell(44, 34)
    private var folder = URL(fileURLWithPath: "/")

    override func setUpWithError() throws { folder = try scratchFolder() }

    private func plant(_ cell: DegreeCell, at date: Double) throws {
        let file = folder.appendingPathComponent(cell.tileName)
        try FileTools.write(Data(), to: file)
        let modified = Date(timeIntervalSinceReferenceDate: date)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
    }

    private func unknown(_ cells: DegreeCell...) -> [DegreeCell: HGTSeamState] {
        var record = HGTSeamRecord(in: folder)
        return record.unknown(cells)
    }

    func testATileIsKnownUntilItOrOneAroundItChanges() throws {
        try plant(here, at: 100)
        try plant(cell(43, 35), at: 100)
        HGTSeamRecord(in: folder).add(unknown(here))
        XCTAssertEqual(unknown(here), [:])
        // A copy keeps its date, and may be older.
        for (changed, date) in [(here, 200.0), (cell(43, 35), 50), (cell(45, 33), 20)] {
            try plant(changed, at: date)
            XCTAssertEqual(Set(unknown(here).keys), [here], changed.name)
            HGTSeamRecord(in: folder).add(unknown(here))
            XCTAssertEqual(unknown(here), [:])
        }
        try plant(cell(46, 34), at: 300)
        XCTAssertEqual(unknown(here), [:], "2 cells away")
    }

    #if !os(Windows)
    /// A cache may be of links to tiles elsewhere. A link keeps its own date.
    func testATileBehindALinkIsKnownUntilItChanges() throws {
        let elsewhere = try scratchFolder().appendingPathComponent("tile")
        func change(at date: Double) throws {
            try FileTools.write(Data(), to: elsewhere)
            let modified = Date(timeIntervalSinceReferenceDate: date)
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: elsewhere.path)
        }
        try change(at: 100)
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent(here.tileName),
            withDestinationURL: elsewhere
        )
        HGTSeamRecord(in: folder).add(unknown(here))
        XCTAssertEqual(unknown(here), [:])
        try change(at: 200)
        XCTAssertEqual(Set(unknown(here).keys), [here])
    }
    #endif

    func testAChangeMeanwhileIsNotTakenForKnown() throws {
        try plant(here, at: 100)
        let before = unknown(here)
        try plant(here, at: 200)
        HGTSeamRecord(in: folder).add(before)
        XCTAssertEqual(Set(unknown(here).keys), [here])
    }

    /// Some disks keep whole seconds, or even ones.
    func testATileJustWrittenIsLookedAtOnceMore() throws {
        try plant(here, at: 100)
        try plant(cell(43, 35), at: Date().timeIntervalSinceReferenceDate - 1)
        HGTSeamRecord(in: folder).add(unknown(here))
        XCTAssertEqual(Set(unknown(here).keys), [here])
        try plant(cell(43, 35), at: Date().timeIntervalSinceReferenceDate - 10)
        HGTSeamRecord(in: folder).add(unknown(here))
        XCTAssertEqual(unknown(here), [:])
    }

    /// As of a file from a machine with another clock.
    func testATileAheadOfTheClockIsKnownToo() throws {
        try plant(here, at: Date().timeIntervalSinceReferenceDate + 86_400)
        HGTSeamRecord(in: folder).add(unknown(here))
        XCTAssertEqual(unknown(here), [:])
    }

    func testWhatAnotherKmapAddsStays() throws {
        let other = cell(10, 10)
        for cell in [here, other] { try plant(cell, at: 100) }
        let first = HGTSeamRecord(in: folder), second = HGTSeamRecord(in: folder)
        first.add(unknown(here))
        second.add(unknown(other))
        XCTAssertEqual(unknown(here, other), [:])
    }

    func testACellWithoutATileIsNotLookedAt() { XCTAssertEqual(unknown(here), [:]) }

    func testARecordOfOtherRulesIsNone() throws {
        try plant(here, at: 100)
        HGTSeamRecord(in: folder).add(unknown(here))
        let file = folder.appendingPathComponent(HGTSeamRecord.fileName)
        let text = try String(contentsOf: file, encoding: .utf8)
        try FileTools.write(text.replacingOccurrences(of: "VERSION=1", with: "VERSION=0"), to: file)
        XCTAssertEqual(Set(unknown(here).keys), [here])
        XCTAssertTrue(CacheClearing.isOwn(HGTSeamRecord.fileName, in: .source))
    }
}
