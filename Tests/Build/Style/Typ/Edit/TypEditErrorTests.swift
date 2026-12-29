import XCTest

@testable import kmap

final class TypEditErrorTests: XCTestCase {
    private let source = TypSource.parse(
        """
        [_polygon]
        Type=0x10
        Xpm="0 0 1 0"
        "1 c #112233"
        [end]

        [_line]
        Type=0x05
        [end]
        """
    )

    func testEveryRefusalNamesWhatItIsAbout() {
        let refusals: [(TypEditError, String)] = [
            (.noSuchSection(.polygon, 0x1f), "0x1f"),
            (.noPicture(0x05), "0x05"),
            (.noSuchColour(0x10, 1), "0x10"),
            (.notAColour("grass"), "grass"),
            (.notALevel(0), "0"),
            (.noNightForm(0x10), "0x10")
        ]
        for (error, mention) in refusals {
            let text = error.errorDescription ?? ""
            XCTAssertTrue(text.lowercased().contains(mention), "\(error): \(text)")
        }
        XCTAssertFalse((TypEditError.noDrawOrder.errorDescription ?? "").isEmpty)
        XCTAssertTrue(
            (TypEditError.alreadyThere(.line, 0x05).errorDescription ?? "")
                .lowercased().contains("0x05")
        )
    }

    func testEditsToASectionThatIsNotThereAreRefused() {
        XCTAssertThrowsError(
            try TypLabelEdit.setLabel(
                in: source,
                kind: .polygon,
                code: 0x77,
                language: 0x04,
                to: "x"
            )
        )
        XCTAssertThrowsError(
            try TypLabelEdit.setFontStyle(
                in: source,
                kind: .polygon,
                code: 0x77,
                to: "NoLabel"
            )
        )
        XCTAssertThrowsError(try TypSectionEdit.removeSection(in: source, kind: .point, code: 0x77))
    }
}
