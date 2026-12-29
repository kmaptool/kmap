import XCTest

@testable import kmap

/// Every glyph of the interface must exist in the fonts of a Windows console.
///
/// Consolas and Cascadia end at WGL4, and any other character is a hollow box.
final class WindowsGlyphsTests: XCTestCase {
    /// The characters of WGL4 beyond ASCII and Cyrillic.
    private let safe = Set(
        "·×÷°±–—…‹›«»•¶§©®™µ¹²³¼½¾¿¡√∞≈≡≤≥−∙¬←↑→↓↔↕↨▀▄█▌▐░▒▓"
            + "─│┌┐└┘├┤┬┴┼═║╔╗╚╝╠╣╦╩╬►◄"
    )

    private func sources() throws -> [URL] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/kmap")
        try XCTSkipUnless(
            FileManager.default.fileExists(atPath: root.path),
            "not a working copy"
        )
        let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        return (all?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
    }

    func testEveryGlyphTheInterfaceDrawsSurvivesAWindowsConsole() throws {
        var homeless: [Character: String] = [:]
        for file in try sources() {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for line in text.components(separatedBy: "\n") {
                // Only the string literals.
                for part in line.components(separatedBy: "\"").enumerated()
                where part.offset % 2 == 1 {
                    for ch in part.element {
                        guard let scalar = ch.unicodeScalars.first, scalar.value > 0x7F,
                            !(0x400...0x4FF).contains(scalar.value),
                            !ch.isLetter, !safe.contains(ch),
                            Glyph.windowsSubstitutes[ch] == nil
                        else { continue }
                        homeless[ch] = file.lastPathComponent
                    }
                }
            }
        }
        XCTAssertTrue(
            homeless.isEmpty,
            "no Windows substitute for: "
                + homeless.map {
                    "\($0.key) U+\(String(format: "%04X", $0.key.unicodeScalars.first!.value)) in \($0.value)"
                }
                .sorted().joined(separator: ", ")
        )
    }

    /// `Surface` draws every cell through `Glyph.drawable`. Printed text does not go through it, so
    /// there the substitution must be in the code that prints.
    func testWhatIsPrintedRatherThanDrawnIsSubstitutedWhereItIsWritten() throws {
        var raw: [String] = []
        for file in try sources() where file.path.contains("/CLI/") {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for (number, line) in text.components(separatedBy: "\n").enumerated() {
                guard !line.contains("Glyph.drawable") else { continue }
                for part in line.components(separatedBy: "\"").enumerated()
                where part.offset % 2 == 1 {
                    for ch in part.element where Glyph.windowsSubstitutes[ch] != nil {
                        raw.append("\(ch) in \(file.lastPathComponent):\(number + 1)")
                    }
                }
            }
        }
        XCTAssertTrue(
            raw.isEmpty,
            "printed without a Windows substitute: "
                + raw.sorted().joined(separator: ", ")
        )
    }

    /// A key name in a sentence is a word, not another character.
    func testAKeyNameInASentenceIsSpelledOut() {
        XCTAssertEqual(KeyNames.spelled(in: "press ⏎ to build"), "press Enter to build")
        XCTAssertEqual(
            KeyNames.spelled(in: "press ⇥ to type it instead"),
            "press Tab to type it instead"
        )
        XCTAssertEqual(KeyNames.spelled(in: "nothing to undo"), "nothing to undo")
    }

    /// On Windows every frame of the spinner must differ: the 10 braille frames map to 4 strokes,
    /// and would repeat at the end of each cycle.
    func testTheWindowsSpinnerTurnsWithoutRepeatingAFrame() {
        let drawn = Glyph.windowsSpinner.map { Glyph.windowsSubstitutes[$0] ?? $0 }
        XCTAssertEqual(Set(drawn).count, drawn.count, "\(drawn) draws the same frame twice")
    }

    func testTheSubstitutesAreThemselvesDrawable() {
        for (_, to) in Glyph.windowsSubstitutes {
            XCTAssertTrue(to.isASCII || safe.contains(to), "\(to) is no better than what it replaces")
        }
    }
}
