import XCTest

@testable import kmap

final class ProfileNamesTests: XCTestCase {
    private let store = SettingsStore()

    override func setUp() {
        let profiles = store.settings.profiles
        addTeardownBlock { [store] in store.update { $0.profiles = profiles } }
        store.update {
            $0.profiles = [BuildProfile(id: "one", name: "Handheld"), BuildProfile(id: "two", name: "Watch")]
        }
    }

    func testANewNameIsNeitherBlankNorAFlagNorTaken() {
        let names = ProfileNames(store: store)
        XCTAssertNil(names.refusal(ofNew: "Bike"))
        for name in ["", "--bike", "watch"] { XCTAssertNotNil(names.refusal(ofNew: name), name) }
        XCTAssertNil(names.refusal(ofNew: "watch", for: ProfileStore(store).profile(named: "Watch")), "its own name")
        XCTAssertNotNil(names.refusal(ofNew: "watch", for: ProfileStore(store).profile(named: "Handheld")))
    }
}
