import XCTest

@testable import kmap

final class StringsTests: XCTestCase {
    /// Found by `Package.swift` above this file. A wrong folder would give no files and no error.
    private static var sourcesDirectory: URL {
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while directory.path != "/" {
            if FileManager.default.fileExists(
                atPath: directory.appendingPathComponent("Package.swift").path
            ) {
                return directory.appendingPathComponent("Sources/kmap", isDirectory: true)
            }
            directory = directory.deletingLastPathComponent()
        }
        return URL(fileURLWithPath: "/nonexistent")
    }

    /// A key in the sources, and whether it is with a count.
    private struct Ask: Hashable {
        let key: String
        let counted: Bool
        let file: String
    }

    /// Without comments, which may have calls as examples. Strings stay.
    private func stripComments(_ text: String) -> String {
        var out = ""
        var index = text.startIndex
        while index < text.endIndex {
            let c = text[index]
            if c == "\"" {
                let (literal, next) = readLiteral(text, from: index)
                out += literal == nil ? String(c) : String(text[index..<next])
                index = literal == nil ? text.index(after: index) : next
                continue
            }
            if text[index...].hasPrefix("//") {
                index = text[index...].firstIndex(of: "\n") ?? text.endIndex
                continue
            }
            if text[index...].hasPrefix("/*") {
                let after = text.index(index, offsetBy: 2)
                if let end = text.range(of: "*/", range: after..<text.endIndex) {
                    index = end.upperBound
                } else {
                    index = text.endIndex
                }
                continue
            }
            out.append(c)
            index = text.index(after: index)
        }
        return out
    }

    /// A Swift string literal and where it ends.
    private func readLiteral(
        _ text: String,
        from start: String.Index
    ) -> (String?, String.Index) {
        guard text[start] == "\"" else { return (nil, start) }
        var value = ""
        var index = text.index(after: start)
        while index < text.endIndex {
            let c = text[index]
            if c == "\\" {
                let next = text.index(after: index)
                guard next < text.endIndex else { return (nil, text.endIndex) }
                switch text[next] {
                case "n": value += "\n"
                case "t": value += "\t"
                case "\"": value += "\""
                case "\\": value += "\\"
                default: value += "\\" + String(text[next])  // `\(` and the rest
                }
                index = text.index(after: next)
                continue
            }
            if c == "\"" { return (value, text.index(after: index)) }
            value.append(c)
            index = text.index(after: index)
        }
        return (nil, text.endIndex)
    }

    /// The keys of 1 file. Literals joined by `+` are 1 key.
    private func asks(in source: String, file: String) -> [Ask] {
        let text = stripComments(source)
        var found: [Ask] = []
        var index = text.startIndex

        while index < text.endIndex {
            guard let open = text[index...].firstIndex(of: "(") else { break }
            defer { index = text.index(after: open) }

            // `t(` or `tn(`, but not the end of a longer name.
            var counted = false
            var nameStart = open
            guard nameStart > text.startIndex else { continue }
            nameStart = text.index(before: nameStart)
            if text[nameStart] == "n" {
                guard nameStart > text.startIndex else { continue }
                nameStart = text.index(before: nameStart)
                counted = true
            }
            guard text[nameStart] == "t" else { continue }
            if nameStart > text.startIndex {
                let before = text[text.index(before: nameStart)]
                if before.isLetter || before.isNumber || before == "_" || before == "."
                    || before == "\""
                {
                    continue
                }
            }

            // The next literals, joined by `+`.
            var parts: [String] = []
            var cursor = text.index(after: open)
            while true {
                while cursor < text.endIndex,
                    text[cursor] == " " || text[cursor] == "\n"
                        || text[cursor] == "\t"
                { cursor = text.index(after: cursor) }
                guard cursor < text.endIndex, text[cursor] == "\"" else { break }
                let (literal, next) = readLiteral(text, from: cursor)
                guard let literal else { break }
                parts.append(literal)
                cursor = next
                var peek = cursor
                while peek < text.endIndex,
                    text[peek] == " " || text[peek] == "\n"
                        || text[peek] == "\t"
                { peek = text.index(after: peek) }
                guard peek < text.endIndex, text[peek] == "+" else { break }
                cursor = text.index(after: peek)
            }

            let key = parts.joined()
            guard !key.isEmpty, !key.contains("\\(") else { continue }
            found.append(Ask(key: key, counted: counted, file: file))
        }
        return found
    }

    private func everythingAsked() throws -> [Ask] {
        let root = StringsTests.sourcesDirectory
        let walker = try XCTUnwrap(
            FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        )
        var out: [Ask] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            // The tables have keys, not calls.
            guard url.lastPathComponent != "Strings.swift" else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            out += asks(in: text, file: url.lastPathComponent)
        }
        return out
    }

    func testTheTablesAnswerForTheLanguageAskedAndNoOther() {
        XCTAssertEqual(Strings.text("Style", in: .ru), "Стиль")
        // English has no table.
        XCTAssertNil(Strings.text("Style", in: .en))
        XCTAssertNil(Strings.text("a string nobody ever wrote", in: .ru))

        XCTAssertEqual(Strings.plural("%d file(s)", in: .ru)?["few"], "%d файла")
        XCTAssertEqual(Strings.plural("%d file(s)", in: .en)?["other"], "%d files")
        XCTAssertNil(Strings.plural("Style", in: .ru), "a flat string has no plural forms")
    }

    func testTheScannerReadsWhatTheScreensActuallyWrite() {
        let source = """
            /* nor t("in a block") */
            let a = t("plain")
            let b = tn("%d file(s)", n)
            let c = t("a long one "
                    + "written across lines")
            let d = t("with \\(interpolation) in it")
            let e = format(t("nested"))
            let f = subtract(x)
            """
        let found = asks(in: source, file: "sample.swift")
        XCTAssertEqual(
            found.map(\.key),
            ["plain", "%d file(s)", "a long one written across lines", "nested"]
        )
        XCTAssertEqual(found.map(\.counted), [false, true, false, false])
    }

    /// The checks below pass without any files too.
    func testTheSourcesAreWhereThisThinksTheyAreAndThereAreALotOfThem() throws {
        let sources = StringsTests.sourcesDirectory
        XCTAssertTrue(FileManager.default.fileExists(atPath: sources.path), sources.path)
        let asked = try everythingAsked()
        XCTAssertGreaterThan(
            asked.count,
            300,
            "the interface asks for far more strings than this"
        )
        XCTAssertGreaterThan(Set(asked.map(\.file)).count, 20, "across far more files")
    }

    func testEveryStringTheInterfaceAsksForHasARussianTranslation() throws {
        var missing: [Ask] = []

        for ask in try everythingAsked() {
            if ask.counted {
                let forms = Strings.plural(ask.key, in: .ru) ?? [:]
                // Russian needs "one", "few" and "many".
                if forms["one"] == nil || forms["few"] == nil || forms["many"] == nil {
                    missing.append(ask)
                }
            } else if Strings.text(ask.key, in: .ru) == nil {
                missing.append(ask)
            }
        }

        XCTAssertTrue(
            missing.isEmpty,
            "untranslated:\n"
                + missing.map { "  \($0.file): \($0.key)" }.joined(separator: "\n")
        )
    }

    func testACountedStringCarriesBothEnglishFormsAsWell() throws {
        // Without a table the key would be shown in 1 form.
        var wrong: [String] = []
        for ask in try everythingAsked() where ask.counted {
            let forms = Strings.plural(ask.key, in: .en) ?? [:]
            if forms["one"] == nil || forms["other"] == nil { wrong.append(ask.key) }
        }
        XCTAssertTrue(wrong.isEmpty, "no English plural forms: \(wrong)")
    }

    func testTheKeysNothingCanScanForAreInTheTablesToo() {
        // Looked up through a variable, so not found by the scan.
        let byHand = [
            "Local", "Russian", "English",  // LabelLanguage
            "Standard (4 levels)", "Smooth (8 levels)",  // LevelsProfile
            "whatever the local mappers wrote — Russian in Russia, German in Germany",
            "mkgmap's default — smaller maps, coarser zoom steps",
            "Amenities", "Shops", "Tourism", "Road features"  // hideable categories
        ]
        for key in byHand {
            XCTAssertNotNil(Strings.text(key, in: .ru), "no translation for \"\(key)\"")
        }
    }
}
