import XCTest

@testable import kmap

final class VersionTests: XCTestCase {
    func testTheVersionIsThreeNumbersAndNothingElse() {
        // Printed by `kmap --version`.
        let parts = Version.number.split(separator: ".")
        XCTAssertEqual(parts.count, 3, Version.number)
        for part in parts {
            XCTAssertNotNil(Int(part), Version.number)
        }
    }

    func testTheGeneratedNumberMatchesTheVersionFile() throws {
        // `make version` writes VersionNumber.swift from the VERSION file, and may be forgotten.
        let file = URL(fileURLWithPath: #filePath)  // Tests/Core/VersionTests.swift
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("VERSION")
        let held = try String(contentsOf: file, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(
            held,
            Version.number,
            "run `make version` — VersionNumber.swift is behind the VERSION file"
        )
    }

    func testTheLineNamesTheProgramAsWellAsTheNumber() {
        XCTAssertEqual(Version.line, "kmap \(Version.number)")
        XCTAssertTrue(Version.full.hasPrefix(Version.line), Version.full)
    }

    func testADebugBuildSaysSoBecauseItsTimingsMeanSomethingElse() {
        // A debug build is several times slower.
        XCTAssertTrue(Version.full.contains("(debug)"), Version.full)
    }
}
