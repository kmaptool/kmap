import XCTest

@testable import kmap

/// `kmap --help` and the READMEs name the same commands and flags.
final class UsageAndReadmeTests: XCTestCase {
    private var usageFlags: Set<String> {
        var found: Set<String> = []
        for line in UsageText.whole.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("--") else { continue }
            // 2 spaces set off the description; a line may name 2 flags, as `--dem, --no-dem`.
            let head = trimmed.components(separatedBy: "  ")[0]
            for word in head.split(whereSeparator: { $0 == "," || $0 == " " }) {
                let name = word.split(separator: "=")[0]
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
                if name.hasPrefix("--") { found.insert(name) }
            }
        }
        return found
    }

    private var usageCommands: Set<String> {
        var found: Set<String> = []
        for line in UsageText.whole.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("kmap ") else { continue }
            // `kmap` alone is padded to the description column.
            let rest = trimmed.dropFirst("kmap ".count)
            guard let first = rest.first, first != " ", first.isLetter || first == "-" else {
                continue
            }
            let name = String(rest.split(separator: " ")[0])
            found.insert(name)
        }
        return found
    }

    private func readme(_ name: String = "README.md") throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Help
            .deletingLastPathComponent()  // CLI
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // repository
        let url = root.appendingPathComponent(name)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path), "not a working copy")
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testTheUsageNamesEveryCommandTheCLIAnswersTo() {
        let spelledOtherwise: Set<String> = ["-h", "help", "-v", "version"]
        XCTAssertEqual(usageCommands, Set(CLI.commands.keys).subtracting(spelledOtherwise))
    }

    func testTheReadmeDocumentsEveryBuildFlag() throws {
        let text = try readme()
        let missing = usageFlags.filter { !text.contains($0) }.sorted()
        XCTAssertTrue(
            missing.isEmpty,
            "not in README.md: " + missing.joined(separator: ", ")
        )
    }

    func testTheRussianReadmeSaysTheSameAsTheEnglishOne() throws {
        let english = try readme()
        let russian = try readme("README.ru.md")
        let commands = usageCommands.filter { english.contains("kmap \($0)") }
        XCTAssertTrue(
            commands.allSatisfy { russian.contains("kmap \($0)") },
            "not in README.ru.md: "
                + commands.filter { !russian.contains("kmap \($0)") }
                .sorted().joined(separator: ", ")
        )
        let flags = usageFlags.filter { english.contains($0) }
        XCTAssertTrue(
            flags.allSatisfy { russian.contains($0) },
            "not in README.ru.md: "
                + flags.filter { !russian.contains($0) }
                .sorted().joined(separator: ", ")
        )
    }

    func testTheReadmeDocumentsEveryCommand() throws {
        let text = try readme()
        let missing = usageCommands.filter { !text.contains("kmap \($0)") }.sorted()
        XCTAssertTrue(
            missing.isEmpty,
            "not in README.md: " + missing.joined(separator: ", ")
        )
    }

    func testTheReadmeInventsNothing() throws {
        let text = try readme()
        var claimed: Set<String> = []
        for line in text.split(separator: "\n") where line.hasPrefix("| `--") {
            for word in line.split(separator: "`") where word.hasPrefix("--") {
                for name in word.split(separator: ",") {
                    let flag = name.split(separator: "=")[0]
                        .split(separator: "\\")[0]
                        .trimmingCharacters(in: CharacterSet(charactersIn: " ,`"))
                    if flag.hasPrefix("--") { claimed.insert(flag) }
                }
            }
        }
        let invented = claimed.filter { !usageFlags.contains($0) }.sorted()
        XCTAssertTrue(
            invented.isEmpty,
            "README names flags the program does not: " + invented.joined(separator: ", ")
        )
    }
}
