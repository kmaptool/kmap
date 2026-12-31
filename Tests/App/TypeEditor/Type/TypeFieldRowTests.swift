import XCTest

@testable import kmap

final class TypeFieldRowTests: XCTestCase {
    /// As in the picture above the fields.
    func testATypedColourWithAnAlphaOf0HasNoSample() throws {
        let section = try XCTUnwrap(TypSource.parse(TypFixture.source).section(.polygon, 0x16))
        let field = try XCTUnwrap(TypeEditField.all(of: section).first { $0.id == "colour 0" })
        let theme = Theme(), columns = TypeEditColumns(width: 80)
        func sample(of draft: String) -> Character? {
            let surface = Surface()
            surface.resize(80, 1)
            TypeFieldRow(
                field: field,
                section: section,
                columns: columns,
                isSelected: true,
                onNight: false,
                draft: draft,
                theme: theme
            ).draw(into: surface, rect: Rect(x: 0, y: 0, w: 80, h: 1))
            return surface.cell(columns.dayX + 1, 0)?.ch
        }
        XCTAssertEqual(sample(of: "#123456"), " ")
        XCTAssertEqual(sample(of: "#12345680"), " ")
        for draft in ["#12345600", "none", "#1234"] {
            XCTAssertEqual(sample(of: draft), Glyph.barEmpty, draft)
        }
    }
}
