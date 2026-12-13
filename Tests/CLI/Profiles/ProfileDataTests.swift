import XCTest

@testable import kmap

final class ProfileDataTests: XCTestCase {
    private let store = SettingsStore()

    func testTheDataHasAFieldForEveryFlag() throws {
        guard case .object(let fields) = ProfileData.of(BuildChoices(), store: store) else {
            return XCTFail("not an object")
        }
        let flags = BuildOptionNames.profile.filter { !$0.hasPrefix("no-") && $0 != "lean-index" }
        let spelled = Set(fields.keys.map { $0.lowercased() })
        XCTAssertEqual(spelled, Set(flags.map { $0.replacingOccurrences(of: "-", with: "") }))
    }

    /// 1 switch at a time, so a field wired to another shows.
    func testEverySwitchMovesItsOwnFieldAndRow() {
        let switches: [(String, String, WritableKeyPath<BuildChoices, Bool>)] = [
            ("contours", "contours", \.contours), ("dem", "dem", \.demLayer), ("summits", "summits", \.fixSummits),
            ("route", "route", \.routable), ("repairEnds", "repair-ends", \.healRoadEnds),
            ("index", "index", \.searchIndex), ("wordIndex", "word-index", \.splitNameIndex),
            ("houseNumbers", "house-numbers", \.houseNumbers), ("sea", "sea", \.generateSea),
            ("customPOIs", "custom-pois", \.customPOIs)
        ]
        var off = BuildChoices()
        for (_, _, path) in switches { off[keyPath: path] = false }
        for (field, row, path) in switches {
            var on = off
            on[keyPath: path] = true
            XCTAssertEqual(changed(from: off, to: on), [field], field)
            let before = rows(off), after = rows(on)
            XCTAssertEqual(Set(after.keys.filter { before[$0] != after[$0] }), [row])
        }
    }

    func testEveryValueIsInItsOwnField() {
        var choices = BuildChoices()
        choices.productName = "Mine"
        choices.styleID = "plain"
        choices.contourInterval = 25
        choices.demSources = "view3"
        choices.levelsID = "standard"
        choices.labelLanguageID = "ru"
        choices.codePage = 1251
        choices.splitMode = "custom"
        choices.parts = 3
        choices.format = "both"
        choices.hiddenFeatures = ["amenity-cafe"]
        choices.descriptions = "street"
        choices.theme = "night"
        choices.shapeOverlap = 512
        choices.landOverlap = 256
        let fields = fields(choices)
        for (name, value) in [
            ("mapName", .string("Mine")), ("style", .string("plain")), ("interval", .int(25)),
            ("sources", .string("view3")), ("levels", .string("standard")), ("labels", .string("ru")),
            ("codePage", .int(1251)), ("split", .string("custom")), ("parts", .int(3)), ("format", .string("both")),
            ("hide", .array([.string("amenity-cafe")])), ("descriptions", .string("street")),
            ("theme", .string("night")), ("overlap", .int(512)), ("landOverlap", .int(256)),
            ("zoomPlan", .string(ZoomPlan.standard.name))
        ] as [(String, JSONValue)] {
            XCTAssertEqual(fields[name], value, name)
        }
    }

    private func fields(_ choices: BuildChoices) -> [String: JSONValue] {
        guard case .object(let fields) = ProfileData.of(choices, store: store) else { return [:] }
        return fields
    }

    private func changed(from old: BuildChoices, to new: BuildChoices) -> [String] {
        let before = fields(old), after = fields(new)
        return after.keys.filter { before[$0] != after[$0] }
    }

    private func rows(_ choices: BuildChoices) -> [String: String] {
        Dictionary(
            uniqueKeysWithValues: ProfileText.rows(BuildProfile(id: "x", name: "x", choices: choices), store: store)
        )
    }
}
