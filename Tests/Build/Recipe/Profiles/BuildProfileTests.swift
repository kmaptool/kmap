import XCTest

@testable import kmap

final class BuildProfileTests: XCTestCase {
    func testLatinNamesComeFirstThenCyrillicAndEachAlphabetIsInItsOwnOrder() {
        let names = ["Ястреб", "garmin 67", "Авто", "Zumo", "Alpha", "яхта", "Ёлка", "Едем"]
        let sorted = names.map { BuildProfile(name: $0) }
            .sorted(by: BuildProfile.precedes)
            .map(\.name)
        XCTAssertEqual(
            sorted,
            ["Alpha", "garmin 67", "Zumo", "Авто", "Едем", "Ёлка", "Ястреб", "яхта"]
        )
    }

    func testTheOrderDoesNotDependOnWhichLanguageTheInterfaceIsSpeaking() {
        let was = L10n.current
        defer { L10n.use(was) }
        let names = ["Zumo", "Авто", "Alpha", "Ёлка"].map { BuildProfile(name: $0) }

        L10n.use(.en)
        let english = names.sorted(by: BuildProfile.precedes).map(\.name)
        L10n.use(.ru)
        let russian = names.sorted(by: BuildProfile.precedes).map(\.name)
        XCTAssertEqual(english, russian)
        XCTAssertEqual(english, ["Alpha", "Zumo", "Авто", "Ёлка"])
    }
}
