import XCTest

@testable import kmap

final class FamilyIDKeepingTests: XCTestCase {
    func testAnIDGivenByHandIsKeptForTheMap() throws {
        let build = PipelineFixture.context { $0.familyID = 6301 }
        let key = BuildRecipe.identityKey(build.recipe.regions)
        let before = build.settings.settings.familyIDs[key]
        defer { build.settings.update { $0.familyIDs[key] = before } }
        FamilyIDKeeping(context: build).keep()
        XCTAssertEqual(build.settings.settings.familyIDs[key], 6301)
    }

    func testAnIDOfAnotherMapIsWarnedOf() {
        let build = keep(6345) { settings, _ in settings.familyIDs["elsewhere"] = 6345 }
        XCTAssertEqual(
            warnings(build),
            ["family id 6345 is also the map of elsewhere's: a device shows only 1 of the 2"]
        )
    }

    func testAMovedIDIsSaidOnce() throws {
        let reserved = try XCTUnwrap(BuildRecipe.reservedFamilyIDs.first)
        let build = keep(6346) { settings, key in settings.movedFamilyIDs[key] = reserved }
        XCTAssertTrue(warnings(build).first?.contains("remove its old copy") ?? false)
        FamilyIDKeeping(context: build).keep()
        XCTAssertEqual(warnings(build).count, 1)
    }

    /// Stored, the next build would move it again.
    func testAReservedIDServesThisRunOnly() throws {
        let reserved = try XCTUnwrap(BuildRecipe.reservedFamilyIDs.first)
        let build = keep(reserved) { settings, key in settings.familyIDs[key] = 6347 }
        XCTAssertEqual(build.settings.settings.familyIDs[BuildRecipe.identityKey(build.recipe.regions)], 6347)
        XCTAssertEqual(warnings(build).count, 1)
    }

    private func keep(_ id: Int, _ change: (inout Settings, String) -> Void = { _, _ in }) -> BuildContext {
        let build = PipelineFixture.context { $0.familyID = id }
        let key = BuildRecipe.identityKey(build.recipe.regions), before = build.settings.settings
        addTeardownBlock {
            build.settings.update {
                $0.familyIDs = before.familyIDs
                $0.movedFamilyIDs = before.movedFamilyIDs
            }
        }
        build.settings.update { change(&$0, key) }
        FamilyIDKeeping(context: build).keep()
        return build
    }

    private func warnings(_ build: BuildContext) -> [String] {
        build.log.snapshot().filter { $0.severity == .warn }.map(\.text)
    }
}
