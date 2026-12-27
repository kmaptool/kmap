import XCTest

@testable import kmap

final class LabelRulesTests: XCTestCase {
    private let georgian = "ბათუმი", emoji = "\u{1F600}"
    private let order = ["name:ru", "name"]

    private func all(_ strings: [String], _ rules: LabelRules) -> StringTraits {
        rules.traits(of: strings).reduce(into: []) { $0.formUnion($1) }
    }

    func testOnlyTheRulesInUseGiveTraits() {
        let strings = ["description", "description:ru", "description:en", "name", "\(emoji) Hut", georgian, "Кафе"]
        XCTAssertEqual(all(strings, LabelRules()), [])
        XCTAssertEqual(
            LabelRules(dropsRepeatedDescriptions: true).traits(of: strings),
            [.descriptionKey, .descriptionKey, .descriptionKey, [], [], [], []]
        )
        XCTAssertEqual(LabelRules(cleans: true).traits(of: strings), [[], [], [], [], .unprintable, [], []])
        let renaming = LabelRules(cleans: true, nameOrder: order, codePage: CodePage.cyrillic)
        XCTAssertEqual(renaming.traits(of: strings)[5], .unreadable)
        XCTAssertEqual(renaming.traits(of: strings)[6], [])
        // Without a table nothing is unreadable.
        XCTAssertEqual(all([georgian], LabelRules(cleans: true, nameOrder: order, codePage: 65001)), [])
    }

    private func applied(
        _ tags: [(String, String)],
        _ rules: LabelRules
    ) -> (tags: [String], isChanged: Bool, tally: RewriteTally) {
        var tags = tags, tally = RewriteTally()
        let found = all(tags.flatMap { [$0.0, $0.1] }, rules)
        let isChanged = rules.apply(to: &tags, found, keepsKind: false, &tally)
        return (tags.map { "\($0.0)=\($0.1)" }, isChanged, tally)
    }

    func testEveryRuleCountsAsAChange() {
        let rules = LabelRules(
            dropsRepeatedDescriptions: true,
            cleans: true,
            nameOrder: order,
            codePage: CodePage.cyrillic
        )
        // Dropped, with nothing to clean in the label.
        let dropped = applied([("name", "Кафе"), ("description", "кафе"), ("website", emoji)], rules)
        XCTAssertEqual(dropped.tags, ["name=Кафе", "website=\(emoji)"])
        XCTAssertTrue(dropped.isChanged)
        XCTAssertEqual(dropped.tally.droppedDescriptions, 1)
        let cleaned = applied([("name", "Кафе \(emoji)")], rules)
        XCTAssertEqual(cleaned.tags, ["name=Кафе"])
        XCTAssertTrue(cleaned.isChanged)
        let renamed = applied([("name", georgian), ("int_name", "Batumi")], rules)
        XCTAssertEqual(renamed.tags, ["name=Batumi", "int_name=Batumi"])
        XCTAssertTrue(renamed.isChanged)
        XCTAssertEqual(renamed.tally.renamed, 1)
        // A name of emoji alone is none after the cleaning.
        let emptied = applied([("name:ru", emoji), ("name", georgian), ("name:en", "Batumi")], rules)
        XCTAssertEqual(emptied.tags, ["name:ru=", "name=Batumi", "name:en=Batumi"])
        let same = applied([("name", "Кафе"), ("website", emoji), ("note", georgian)], rules)
        XCTAssertFalse(same.isChanged)
    }

    func testTheJoinersOfAPersianNameAreKeptOnlyWhereAsked() {
        let name = [("name", "\u{0645}\u{06CC}\u{200C}\u{0631}\u{0648}\u{0645}")]
        XCTAssertTrue(applied(name, LabelRules(cleans: true)).isChanged)
        let kept = applied(name, LabelRules(cleans: true, keepsJoiners: true, codePage: CodePage.arabic))
        XCTAssertEqual(kept.tags, ["name=" + name[0].1])
        XCTAssertFalse(kept.isChanged)
    }

    func testANameEmptiedByTheCleaningGivesWayToTheLastResorts() {
        let rules = LabelRules(cleans: true, nameOrder: ["name"], codePage: CodePage.westernEuropean)
        let emptied = applied([("name", emoji), ("name:en", "Pizza")], rules)
        XCTAssertEqual(emptied.tags, ["name=Pizza", "name:en=Pizza"])
        // Baltic has no table of the unreadable letters.
        let baltic = LabelRules(cleans: true, nameOrder: ["name"], codePage: 1257)
        XCTAssertEqual(applied([("name", emoji), ("name:en", "Pizza")], baltic).tags[0], "name=Pizza")
        XCTAssertEqual(applied([("name", emoji), ("shop", "pizza")], rules).tags, ["name=", "shop=pizza"])
        // The sign is a letter in Unicode, which would cost the name.
        let signed = applied([("name", "\u{2139}\u{FE0F} Info"), ("name:en", "Other")], rules)
        XCTAssertEqual(signed.tags[0], "name=Info")
    }

    /// As the rules of a style take the first tag there is.
    func testADescriptionThatReadsIsTaken() {
        let rules = LabelRules(
            cleans: true,
            descriptionOrder: DescriptionKeys.order(language: "ru"),
            codePage: CodePage.cyrillic
        )
        let chosen = applied([("description", georgian), ("description:en", "A port")], rules)
        XCTAssertEqual(chosen.tags, ["description=A port", "description:en=A port"])
        XCTAssertTrue(chosen.isChanged)
        XCTAssertEqual(chosen.tally.renamed, 0)
        let alone = applied([("description", georgian), ("name:en", "Batumi")], rules)
        XCTAssertFalse(alone.isChanged, "a name is no description")
    }
}
