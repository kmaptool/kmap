import XCTest

@testable import kmap

final class RecoveredLookTests: XCTestCase {
    private var rules = URL(fileURLWithPath: "/tmp")

    private var typ: TypBinary {
        let track = TypBinary.Element(
            kind: .line,
            type: 0x0a,
            subtype: 0,
            colours: ["#996600", "#FFFFFF"],
            bitmap: nil,
            bitmapHeight: 0,
            dayImage: nil,
            nightImage: nil,
            labels: [],
            fontStyle: nil,
            dayLabelColour: nil,
            nightLabelColour: nil,
            lineWidth: 2,
            borderWidth: 1,
            usesOrientation: false,
            exact: true
        )
        return TypBinary(
            codePage: 1251,
            familyID: 6324,
            productID: 1,
            polygons: [],
            lines: [track],
            points: [],
            drawOrder: []
        )
    }

    override func setUpWithError() throws {
        rules = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("look-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rules, withIntermediateDirectories: true)
        try "highway=track [0x0a resolution 22]\n".write(
            to: rules.appendingPathComponent("lines"),
            atomically: true,
            encoding: .utf8
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: rules)
    }

    func testTheirPictureIsPortedOntoOurNumberAndCounted() {
        let log = Log()
        var report = report()
        write(typ, log, into: &report)
        XCTAssertEqual(report.codePage, 1251)
        XCTAssertEqual(report.ported[.line], 1)
        XCTAssertTrue(report.style.contains("#996600"))
        XCTAssertTrue(
            log.snapshot().contains { $0.text == "recovered 1 \(MapElementKind.line.plural) onto kmap's numbers" }
        )
    }

    func testAMapWithNoTypHasNoLookToRecover() {
        let log = Log()
        var report = report()
        write(nil, log, into: &report)
        XCTAssertTrue(report.style.isEmpty)
        XCTAssertTrue(log.snapshot().contains { $0.text.contains("carries no TYP") })
    }

    func testNothingSeenOftenEnoughRecoversNothing() {
        let log = Log()
        var report = RecoveryReport()
        report.codesByTag = ["highway=track": ["La": PortThresholds.fewestToPort - 1]]
        write(typ, log, into: &report)
        XCTAssertTrue(report.ported.isEmpty)
        XCTAssertTrue(log.snapshot().contains { $0.text == "nothing recovered onto kmap's numbers" })
    }

    private func write(_ typ: TypBinary?, _ log: Log, into report: inout RecoveryReport) {
        let look = RecoveredLook(typ: typ, log: log, rulesDirectory: rules)
        look.write(look.mapping(report, zooms: [:])?.ported() ?? [], into: &report)
    }

    private func report() -> RecoveryReport {
        var report = RecoveryReport()
        report.codesByTag = ["highway=track": ["La": 40]]
        report.extentByTag = ["highway=track": ["La": 4000]]
        return report
    }
}
