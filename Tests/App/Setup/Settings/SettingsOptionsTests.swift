import XCTest

@testable import kmap

@MainActor
final class SettingsOptionsTests: ScreenTestCase {
    func testOnlyTheSettingsThatAreNotTypedHaveAList() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }

        for field in [
            SettingsField.connections, .toolchainUpdates, .heap,
            .maxNodes, .keepWork
        ] {
            XCTAssertNotNil(
                SettingsOptions(store: ctx.settings).picker(for: field),
                "\(field) should offer a list"
            )
        }
        XCTAssertNil(SettingsOptions(store: ctx.settings).picker(for: .output))
        XCTAssertNil(SettingsOptions(store: ctx.settings).picker(for: .mkgmapJar))
    }

    func testChoosingFromTheListSetsTheValue() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }

        settings.update { $0.maxNodesPerTile = SettingsOptions.nodes[0] }
        let options = SettingsOptions(store: ctx.settings)
        XCTAssertEqual(options.picker(for: .maxNodes)?.at, 0, "the list opens on the value in force")
        _ = options.choose(3, of: .maxNodes)
        XCTAssertEqual(ctx.settings.settings.maxNodesPerTile, SettingsOptions.nodes[3])

        settings.update { $0.toolchainUpdates = .monthly }
        XCTAssertEqual(options.picker(for: .toolchainUpdates)?.labels.count, 6)
        XCTAssertEqual(
            options.picker(for: .toolchainUpdates)?.at,
            ToolchainUpdates.allCases.firstIndex(of: .monthly)
        )
        _ = options.choose(ToolchainUpdates.allCases.firstIndex(of: .never)!, of: .toolchainUpdates)
        XCTAssertEqual(ctx.settings.settings.toolchainUpdates, .never)

        settings.update { $0.javaHeapGB = 0 }
        XCTAssertEqual(options.picker(for: .heap)?.at, 0)
        XCTAssertTrue(
            options.picker(for: .heap)?.labels.first?.contains("auto") ?? false,
            "a heap of nothing reads as automatic, with the size it worked out"
        )
        _ = options.choose(4, of: .heap)
        XCTAssertEqual(ctx.settings.settings.javaHeapGB, SettingsOptions.heaps[4])

        _ = options.choose(1, of: .keepWork)
        XCTAssertTrue(ctx.settings.settings.keepWorkFiles)
        _ = options.choose(0, of: .keepWork)
        XCTAssertFalse(ctx.settings.settings.keepWorkFiles)
    }

    func testAStoredValueOutsideTheListIsInTheList() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }
        let options = SettingsOptions(store: ctx.settings)

        settings.update {
            $0.maxNodesPerTile = 1_000_000; $0.javaHeapGB = 10
        }
        for (field, label) in [(SettingsField.maxNodes, "1000k"), (.heap, "10 GB")] {
            let list = options.picker(for: field)
            XCTAssertEqual(list.map { $0.labels[$0.at] }, label)
        }
        _ = options.choose(0, of: .maxNodes)
        XCTAssertEqual(ctx.settings.settings.maxNodesPerTile, SettingsOptions.nodes[0])
        _ = options.step(.heap, by: 1)
        XCTAssertEqual(ctx.settings.settings.javaHeapGB, 12)
    }

    func testAChoiceIsTheValueOnTheScreenWhateverTheFileHasByNow() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }
        settings.update { $0.javaHeapGB = 10 }
        let options = SettingsOptions(store: ctx.settings)
        let at = options.picker(for: .heap)?.labels.firstIndex(of: "16 GB")
        SettingsStore().update { $0.javaHeapGB = 8 }
        _ = options.choose(at ?? 0, of: .heap)
        XCTAssertEqual(settings.settings.javaHeapGB, 16)

        settings.update { $0.maxNodesPerTile = 1_234_567 }
        let labels = options.picker(for: .maxNodes)?.labels ?? []
        SettingsStore().update { $0.maxNodesPerTile = SettingsOptions.nodes[0] }
        _ = options.choose(labels.count - 1, of: .maxNodes)
        XCTAssertEqual(settings.settings.maxNodesPerTile, SettingsOptions.nodes.last)
    }
}
