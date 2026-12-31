import XCTest

@testable import kmap

@MainActor
final class IconDonorScreenTests: LibraryStyleTestCase {
    func testEscGoesBackToTheStyle() async throws {
        let empty = try TypLibrary.create(named: "zz-donor-\(UUID().uuidString.prefix(8))")
        let screen = IconDonorScreen(kind: .point, target: nil) { _ in }
        drawn(screen)
        let row = try XCTUnwrap(screen.styles?.firstIndex { $0.typURL?.lastPathComponent == empty.lastPathComponent })
        moveDown(screen, by: row + 1)
        press(.enter, on: screen)
        XCTAssertEqual(screen.stage, .types)
        XCTAssertNotNil(screen.message)
        press(.esc, on: screen)
        XCTAssertEqual(screen.stage, .styles)
        XCTAssertNil(screen.message)
        XCTAssertEqual(screen.list.selected, row + 1, "back on the style it came from")
    }

    /// The first Enter loads the picture, the second uses it.
    func testAChangedPathDropsThePicture() async throws {
        let screen = IconDonorScreen(kind: .point, target: nil) { _ in }
        drawn(screen)
        let picture = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        addTeardownBlock { FileTools.removeIfPresent(picture) }
        try FileTools.write(PNG.corners(size: 20, block: 5), to: picture)
        press(.tab, .paste(picture.path), .enter, on: screen)
        XCTAssertNotNil(screen.file.icon)
        press(.char("x"), on: screen)
        XCTAssertNil(screen.file.icon)
    }

    func testOnlyAPointTakesAPictureFile() async {
        for kind in [MapElementKind.line, .polygon] {
            let screen = IconDonorScreen(kind: kind, target: nil) { _ in }
            drawn(screen)
            press(.enter, on: screen)
            XCTAssertEqual(screen.stage, .styles)
            XCTAssertNotNil(screen.message)
        }
    }
}
