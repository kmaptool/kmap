import XCTest

@testable import kmap

final class StyleTypeRowTests: XCTestCase {
    private func row(_ label: String) throws -> StyleTypeRow {
        let source = TypSource.parse("[_polygon]\nType=0x16\n\(label)\n[end]")
        let section = try XCTUnwrap(source.section(.polygon, 0x16))
        return StyleTypeRow(kind: .polygon, code: 0x16, meaning: nil, reference: nil, section: section)
    }

    /// Without a rule the column has what Garmin means by the code, unless that is the name already.
    func testTheMeaningIsShownOnce() throws {
        let meaning = try XCTUnwrap(GarminStandard.meaning(.polygon, 0x16, russian: false))
        let named = try row("String=0x00,Reserve")
        XCTAssertEqual(named.name(preferringRussian: false), "Reserve")
        XCTAssertEqual(named.tagColumn(preferringRussian: false), meaning)
        let russian = try row("String=0x19,Заповедник")
        XCTAssertEqual(russian.name(preferringRussian: false), meaning)
        XCTAssertEqual(russian.tagColumn(preferringRussian: false), "")
    }
}
