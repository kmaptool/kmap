import XCTest

@testable import kmap

final class RussianLabelPassTests: RuleTestCase {
    /// Of a file where a pier is drawn.
    private func rules(in file: String) throws -> [String] {
        let text = try run(RussianLabelPass(), on: "man_made=pier [0x01 resolution 24]\n", in: file)
        let rules = text.components(separatedBy: "\n")
            .filter { $0.contains("{ name ") && !$0.hasPrefix("kmap:word=") }
        XCTAssertGreaterThan(rules.count, 10)
        XCTAssertTrue(rules.allSatisfy { !$0.contains("[0x") && $0.contains(" & name!=*") }, "they draw nothing")
        // mkgmap reads `!` and `~` and refuses the style.
        XCTAssertFalse(text.contains("!~"))
        return rules
    }

    private func word(_ tag: String) throws -> String {
        try XCTUnwrap(WordList.rows(of: StyleAssets.russianLabels).first { $0.key == tag }, tag).value
    }

    /// The words kept for each rule of the text, with what follows it.
    private func kept(in text: String) -> [(rule: String, words: [String], after: String)] {
        let lines = text.components(separatedBy: "\n")
        return lines.indices.filter { lines[$0].contains("[0x") }.map { at in
            let above = lines[..<at].reversed().prefix { $0.contains("{ add kmap:word=") }
            return (lines[at], above.reversed().map { $0.components(separatedBy: " & ")[0] }, lines[at + 1])
        }
    }

    /// So a pub with a shop is a pub where it is drawn as one.
    func testAWordIsKeptForTheRuleBelowItAlone() throws {
        let text = try run(
            RussianLabelPass(),
            on: """
                building=* & amenity=* [0x01 resolution 24 continue]
                tourism=attraction |
                    shop=outpost [0x02]
                historic=* & historic!=yes [0x03]
                leisure=* [0x04]
                <finalize>
                name=* {name '${name}'}
                """,
            in: "polygons"
        )
        let kept = kept(in: text.replacingOccurrences(of: " |\n    ", with: " | "))
        XCTAssertEqual(kept.count, 4)
        XCTAssertTrue(kept[0].words.contains("amenity=bar"))
        XCTAssertFalse(kept[0].words.contains("shop=outpost"))
        XCTAssertEqual(kept[1].words, ["shop=outpost", "tourism=attraction"], "the vague one last")
        XCTAssertTrue(kept[2].words.contains("historic=yes"), "it goes with the rule that draws nothing")
        XCTAssertTrue(kept.allSatisfy { $0.after == "kmap:word=* { delete kmap:word }" })
        XCTAssertTrue(text.contains("[0x02]\nkmap:word=* { delete kmap:word }"), "below the last line of a rule")
        let bar = "amenity=bar & brand!=* & operator!=* { add kmap:word='${ref}' | '\(try word("amenity=bar"))' }"
        XCTAssertTrue(text.contains(bar), "a raw value given for a name by a rule between is no name")
    }

    /// Ahead of the labels of the file, and what no rule has named after them, in the order of the
    /// drawing, a vague word last.
    func testTheWordsAreReadInFinalize() throws {
        let text = try run(
            RussianLabelPass(),
            on:
                "tourism=attraction [0x01]\nshop=bakery [0x02]\namenity=bar [0x03]\n<finalize>\nname=* {name '${name}'}",
            in: "points"
        )
        let end = try XCTUnwrap(text.components(separatedBy: "\n<finalize>\n").last)
        let places = try [
            "kmap:word=* & name!=* { name '${kmap:word}' }", "name=* {name '${name}'}", "shop=bakery & name!=*",
            "amenity=bar & name!=*", "man_made=chimney & name!=*", "tourism=attraction & name!=*"
        ].map { try XCTUnwrap(end.firstRange(of: $0), $0).lowerBound }
        XCTAssertEqual(places, places.sorted())
    }

    /// What a place offers is more exact than its kind.
    func testADetailGoesAheadOfEveryRule() throws {
        let text = try run(RussianLabelPass(), on: "man_made=pier [0x01]", in: "points")
        let ahead = try XCTUnwrap(text.components(separatedBy: "\nman_made=pier & brand").first)
        XCTAssertTrue(ahead.contains("\ncuisine=pizza & name!=* & brand!=* & operator!=* { name '"))
    }

    func testANumberFollowsTheWordAheadOfEveryRule() throws {
        let text = try run(RussianLabelPass(), on: "man_made=pier [0x01]", in: "points")
        let ahead = try XCTUnwrap(text.components(separatedBy: "\nman_made=pier [0x01]").first)
        for tag in ["man_made=pier", "man_made=chimney", "man_made=water_well"] {
            XCTAssertTrue(ahead.contains("\(tag) & name!=* & brand!=* & operator!=* & ref=* & "), tag)
        }
    }

    func testAPointTakesTheWordOnlyWithNothingElseToSay() throws {
        for rule in try rules(in: "points") {
            XCTAssertTrue(
                rule.contains("& name!=* & brand!=* & operator!=* { name '${ref}' | '")
                    || (rule.contains("& name!=* & brand!=* & operator!=* & ref=* & !(ref ~ '(?iuU)")
                        && rule.hasSuffix(" ${ref}' }")),
                rule
            )
            XCTAssertEqual(rule.hasPrefix("barrier="), rule.contains("mkgmap:area2poi!=true"), rule)
        }
    }

    /// Or a gazebo would be a shelter, as the first label stays.
    func testWhatTheRulesNameWhereTheyDrawItIsNamedHereOnlyByItsRef() throws {
        let real = try String(
            contentsOf: RealBaseStyle.preparedDirectory().appendingPathComponent("points"),
            encoding: .utf8
        )
        let points = try run(RussianLabelPass(), on: real, in: "points").components(separatedBy: "\n")
            .filter { $0.contains("& brand!=* & operator!=*") && $0.contains("{ name '") }
        let drawn = real.components(separatedBy: "\n")
        for tag in ["amenity=shelter", "man_made=water_well"] {
            let named = points.filter { $0.hasPrefix("\(tag) ") }
            XCTAssertEqual(named.count, 1, tag)
            XCTAssertTrue(named.allSatisfy { $0.contains(" & ref=* & ") && $0.hasSuffix(" ${ref}' }") }, tag)
            XCTAssertTrue(
                drawn.contains { $0.hasPrefix("\(tag) ") && $0.contains("[0x") && $0.contains("name '") },
                "\(tag) has a name where it is drawn"
            )
        }
    }

    func testABarrierNamesNoArea() throws {
        XCTAssertFalse(try rules(in: "polygons").contains { $0.hasPrefix("barrier=") })
    }

    /// An area reaches the line rules first, where the word waits for a brand.
    func testAnOpenLineAndABarrierTakeTheWordWhateverTheirOperator() throws {
        let lines = try rules(in: "lines")
        for rule in lines {
            // The fence of a pitch is no pitch.
            XCTAssertEqual(
                rule.hasPrefix("sport=") || rule.hasPrefix("cuisine="),
                rule.contains(" & barrier!=* & "),
                rule
            )
            XCTAssertTrue(
                rule.contains("brand!=* & operator!=*") || rule.contains("is_closed()=false")
                    || rule.hasPrefix("barrier="),
                rule
            )
        }
        let pier = try XCTUnwrap(WordList.rows(of: StyleAssets.russianLabels).first { $0.key == "man_made=pier" }).value
        XCTAssertTrue(
            lines.contains(
                "man_made=pier & name!=* & is_closed()=false & ref=* & !(ref ~ '(?iuU)\(pier)\\b.*') { name '\(pier) ${ref}' }"
            )
        )
    }

    /// It would end the statement.
    func testAValueWithASemicolonIsQuoted() throws {
        let conditions = try rules(in: "points").map { $0.components(separatedBy: " & ")[0] }.filter {
            $0.contains(";")
        }
        XCTAssertFalse(conditions.isEmpty)
        XCTAssertTrue(conditions.allSatisfy { $0.contains("='") && $0.hasSuffix("'") }, "\(conditions)")
    }
}
