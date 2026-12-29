import XCTest

@testable import kmap

final class TranslationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        let before = L10n.current
        addTeardownBlock { L10n.use(before) }
    }

    func testAKeyIsItsOwnEnglishText() {
        L10n.use(.en)
        // A key without a translation is shown as it is.
        XCTAssertEqual(t("Style"), "Style")
        XCTAssertEqual(
            t("a string nobody ever put in the catalogue"),
            "a string nobody ever put in the catalogue"
        )
    }

    func testRussianComesOutOfTheCatalogue() {
        L10n.use(.ru)
        XCTAssertEqual(t("Style"), "Стиль")
        XCTAssertEqual(t("menu"), "меню")
        // English without a translation.
        XCTAssertEqual(
            t("a string nobody ever put in the catalogue"),
            "a string nobody ever put in the catalogue"
        )
    }

    func testValuesAreDroppedIntoTheStringRatherThanAppendedToIt() {
        L10n.use(.en)
        XCTAssertEqual(
            t("%@ is now the default", "Borrowed"),
            "Borrowed is now the default"
        )
        // The order may differ in a translation.
        XCTAssertEqual(
            t("%1$@ exited with code %2$d", "mkgmap", 3),
            "mkgmap exited with code 3"
        )
    }

    func testACountedStringTakesTheFormThatGoesWithItsNumber() {
        L10n.use(.en)
        XCTAssertEqual(tn("%d file(s)", 1), "1 file")
        XCTAssertEqual(tn("%d file(s)", 3), "3 files")

        L10n.use(.ru)
        XCTAssertEqual(tn("%d file(s)", 1), "1 файл")
        XCTAssertEqual(tn("%d file(s)", 3), "3 файла")
        XCTAssertEqual(tn("%d file(s)", 7), "7 файлов")
        XCTAssertEqual(tn("%d file(s)", 21), "21 файл")
    }

    func testACountedStringCanCarrySomethingElseAsWell() {
        L10n.use(.ru)
        XCTAssertEqual(
            tn("cleared %d extract(s), %@", 2, "1.4 GB"),
            "очищено 2 выгрузки, 1.4 GB"
        )
    }

    func testACountNobodyGaveAPluralFormFallsBackRatherThanBlanks() {
        L10n.use(.ru)
        let out = tn("%d of nothing anybody translated", 5)
        XCTAssertEqual(out, "5 of nothing anybody translated")
    }
}
