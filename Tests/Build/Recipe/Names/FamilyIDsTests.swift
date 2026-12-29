import XCTest

@testable import kmap

final class FamilyIDsTests: RecipeTestCase {
    func testTheIdentityKeyDoesNotDependOnTheOrderTheRegionsWereChosenIn() {
        // 2 maps with 1 key would have the same tile numbers and hide each other on a device.
        let a = region("continent/region-a", "Region A")
        let b = region("continent/region-b", "Region B")
        XCTAssertEqual(FamilyIDs.key(for: [a, b]), FamilyIDs.key(for: [b, a]))
        XCTAssertEqual(FamilyIDs.key(for: [a, b]), "continent/region-a+continent/region-b")
    }

    func testASetIsNotTheSameIdentityAsOneOfItsMembers() {
        let a = region("continent/region-a", "Region A")
        let b = region("continent/region-b", "Region B")
        XCTAssertNotEqual(FamilyIDs.key(for: [a]), FamilyIDs.key(for: [a, b]))
    }

    func testPastTheBandTheIdsGoOnRatherThanRepeat() {
        let store = SettingsStore()
        let band = Dictionary(uniqueKeysWithValues: (6300..<7000).map { ("band/\($0)", $0) })
        store.update { $0.familyIDs.merge(band) { old, _ in old } }
        defer { store.update { settings in for key in band.keys { settings.familyIDs[key] = nil } } }
        let first = FamilyIDs(store).id(for: "past/1")
        let second = FamilyIDs(store).id(for: "past/2")
        defer {
            store.update {
                $0.familyIDs["past/1"] = nil; $0.familyIDs["past/2"] = nil
            }
        }
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(FamilyID.range.contains(first))
        XCTAssertTrue(FamilyID.range.contains(second))
    }

    /// 6324 is the default of mkgmap, so a map made by another tool may have it.
    func testMkgmapsDefaultFamilyIsNeverHandedOut() {
        let store = SettingsStore()
        let band = Dictionary(uniqueKeysWithValues: (6300..<6324).map { ("before/\($0)", $0) })
        store.update { $0.familyIDs.merge(band) { old, _ in old } }
        defer { store.update { settings in for key in band.keys { settings.familyIDs[key] = nil } } }
        let next = FamilyIDs(store).id(for: "after-the-band")
        defer { store.update { $0.familyIDs["after-the-band"] = nil } }
        XCTAssertNotEqual(next, 6324)
        XCTAssertTrue(FamilyID.reserved.contains(6324))
    }

    /// An id given before it was reserved is replaced once, and the build reports the old one.
    func testAStoredReservedIdIsMovedOnce() {
        let store = SettingsStore()
        let key = "stored-6324-\(UUID().uuidString)"
        store.update { $0.familyIDs[key] = 6324 }
        defer { store.update { $0.familyIDs[key] = nil } }
        let moved = FamilyIDs(store).id(for: key)
        XCTAssertNotEqual(moved, 6324)
        XCTAssertEqual(FamilyIDs(store).moved(for: key), 6324)
        XCTAssertEqual(FamilyIDs(store).id(for: key), moved, "and kept from then on")
    }

    /// Also where the id was replaced on a screen and no build followed.
    func testTheMoveNoteOutlivesTheRun() {
        let key = "noted-6324-\(UUID().uuidString)"
        let first = SettingsStore()
        first.update { $0.familyIDs[key] = 6324 }
        defer {
            first.update {
                $0.familyIDs[key] = nil; $0.movedFamilyIDs[key] = nil
            }
        }
        let moved = FamilyIDs(first).id(for: key)
        let second = SettingsStore()
        XCTAssertEqual(FamilyIDs(second).id(for: key), moved)
        XCTAssertEqual(FamilyIDs(second).moved(for: key), 6324)
    }

    /// A form shows the next id and does not take it.
    func testAPreviewSavesNothing() {
        let store = SettingsStore()
        let key = "preview-\(UUID().uuidString)"
        let shown = FamilyIDs(store).preview(for: key)
        XCTAssertNil(SettingsStore().settings.familyIDs[key])
        XCTAssertEqual(FamilyIDs(store).preview(for: key), shown)
    }

    func testAFamilyIdUnder1000IsRefused() async {
        let code = await CLI.run(["build", "region-a", "--family-id=42"])
        XCTAssertEqual(code, 2)
    }
}
