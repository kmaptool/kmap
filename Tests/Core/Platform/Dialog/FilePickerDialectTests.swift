import XCTest

@testable import kmap

final class FilePickerDialectTests: XCTestCase {
    func testTheMacIsAskedForAFileOfTheTypesWanted() {
        let arguments = FilePickerDialect.osascript.arguments(
            for: .file(extensions: ["typ", "img"]),
            startingAt: URL(fileURLWithPath: "/Volumes/Disk"),
            prompt: "import a TYP"
        )
        XCTAssertEqual(arguments.first, "-e")
        let script = arguments.last ?? ""
        XCTAssertTrue(script.contains("choose file"))
        XCTAssertTrue(script.contains("of type {\"typ\", \"img\"}"))
        XCTAssertTrue(script.contains("default location POSIX file \"/Volumes/Disk\""))
        XCTAssertTrue(script.hasPrefix("POSIX path of"), "the path is what is wanted back")
    }

    func testAQuoteInTheStartingPathDoesNotEndTheScript() {
        let script =
            FilePickerDialect.osascript.arguments(
                for: .directory,
                startingAt: URL(fileURLWithPath: #"/Volumes/Maps "old"\x"#),
                prompt: "pick"
            ).last ?? ""
        #if os(Windows)
        // In a file URL there a backslash is a separator.
        XCTAssertTrue(script.contains(#"POSIX file "/Volumes/Maps \"old\"/x""#), script)
        #else
        XCTAssertTrue(script.contains(#"POSIX file "/Volumes/Maps \"old\"\\x""#), script)
        #endif
    }

    func testAFolderIsADifferentQuestionEverywhere() {
        XCTAssertTrue(
            FilePickerDialect.osascript.arguments(
                for: .directory,
                startingAt: nil,
                prompt: "Output folder"
            )
            .last?.contains("choose folder") == true
        )
        XCTAssertTrue(
            FilePickerDialect.zenity.arguments(
                for: .directory,
                startingAt: nil,
                prompt: "Output folder"
            )
            .contains("--directory")
        )
        XCTAssertTrue(
            FilePickerDialect.kdialog.arguments(
                for: .directory,
                startingAt: nil,
                prompt: "Output folder"
            )
            .contains("--getexistingdirectory")
        )
    }

    func testZenityIsGivenTheExtensionsAsPatterns() {
        let arguments = FilePickerDialect.zenity.arguments(
            for: .file(extensions: ["png", "svg"]),
            startingAt: nil,
            prompt: "an icon"
        )
        XCTAssertTrue(arguments.contains("--file-filter=*.png *.svg"))
    }

    func testAPromptCannotBreakOutOfTheScriptItIsPutIn() {
        // The prompt is in quotes in the AppleScript, so its own quote would end the string.
        let arguments = FilePickerDialect.osascript.arguments(
            for: .directory,
            startingAt: nil,
            prompt: "say \"hi\"\nand more"
        )
        let script = arguments.last ?? ""
        XCTAssertFalse(script.contains("\n"))
        XCTAssertEqual(
            script.filter { $0 == "\"" }.count,
            2,
            "one pair of quotes, around the prompt: \(script)"
        )
    }
}
