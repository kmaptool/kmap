import XCTest

@testable import kmap

final class PowerShellDialogTests: XCTestCase {
    /// The script decoded from the base64.
    private func windowsScript(
        _ wanted: FilePickerWanted,
        prompt: String,
        startingAt start: URL? = nil,
        windowsPath: @escaping (URL) -> String? = { _ in nil }
    )
        throws -> String
    {
        let arguments = FilePickerDialect.powershell.arguments(
            for: wanted,
            startingAt: start,
            prompt: prompt,
            windowsPath: windowsPath
        )
        XCTAssertEqual(arguments.first, "-NoProfile")
        XCTAssertTrue(arguments.contains("-Sta"), "WinForms needs a single-threaded apartment")
        let index = try XCTUnwrap(arguments.firstIndex(of: "-EncodedCommand"))
        XCTAssertLessThan(index + 1, arguments.count)
        let data = try XCTUnwrap(Data(base64Encoded: arguments[index + 1]))
        // `-EncodedCommand` is in little-endian UTF-16.
        XCTAssertEqual(data.count % 2, 0)
        let units = stride(from: 0, to: data.count, by: 2).map {
            UInt16(data[$0]) | UInt16(data[$0 + 1]) << 8
        }
        return String(decoding: units, as: UTF16.self)
    }

    func testWindowsIsAskedForAFileOfTheTypesWanted() throws {
        let script = try windowsScript(.file(extensions: ["typ", "img"]), prompt: "import a TYP")
        XCTAssertTrue(script.contains("OpenFileDialog"), script)
        XCTAssertTrue(script.contains("$d.Filter = 'Supported|*.typ;*.img|All files|*.*'"), script)
        XCTAssertTrue(script.contains("$d.Title = 'import a TYP'"), script)
        XCTAssertTrue(script.contains("$d.FileName"), script)
    }

    func testWindowsIsAskedForAFolderWithTheOtherDialogEntirely() throws {
        let script = try windowsScript(.directory, prompt: "Output folder")
        XCTAssertTrue(script.contains("FolderBrowserDialog"), script)
        XCTAssertTrue(script.contains("$d.Description = 'Output folder'"), script)
        XCTAssertTrue(script.contains("$d.SelectedPath"), script)
    }

    func testProgressReportingIsSilencedBecauseItArrivesAsXmlGluedToTheAnswer() throws {
        // `Add-Type` reports its progress, which PowerShell writes as CLIXML in the line of the
        // answer when the output is a pipe.
        let script = try windowsScript(.directory, prompt: "pick")
        XCTAssertTrue(script.hasPrefix("$ProgressPreference = 'SilentlyContinue'"), script)
    }

    func testTheAnswerComesBackAsUtf8SoACyrillicFolderSurvivesThePipe() throws {
        let script = try windowsScript(.directory, prompt: "pick")
        XCTAssertTrue(
            script.contains("[Console]::OutputEncoding = [System.Text.Encoding]::UTF8"),
            script
        )
    }

    func testTheStartingFolderIsHandedOverAsAWindowsPath() throws {
        let script = try windowsScript(
            .file(extensions: []),
            prompt: "pick",
            startingAt: URL(fileURLWithPath: "/mnt/e/Garmin"),
            windowsPath: { _ in #"E:\Garmin"# }
        )
        XCTAssertTrue(script.contains(#"$d.InitialDirectory = 'E:\Garmin'"#), script)
    }

    func testAFolderInsideLinuxIsSimplyNotOfferedAsAStartingPoint() throws {
        // The dialog finds no path without a drive letter, so none is given.
        let script = try windowsScript(
            .directory,
            prompt: "pick",
            startingAt: URL(fileURLWithPath: "/home/k/.kmap")
        )
        XCTAssertFalse(script.contains("SelectedPath = "), script)
    }

    func testAQuoteInAPromptCannotEndTheStringItSitsIn() throws {
        // PowerShell writes a quote in a string twice.
        let script = try windowsScript(.directory, prompt: "it's a 'folder'")
        XCTAssertTrue(script.contains("$d.Description = 'it''s a ''folder'''"), script)
    }

    func testTheScriptIsHandedOverEncodedRatherThanQuoted() {
        // The arguments become 1 command line on the way. Base64 has no special characters.
        let arguments = FilePickerDialect.powershell.arguments(
            for: .directory,
            startingAt: nil,
            prompt: #"a " quote \ and a slash"#
        )
        let encoded = arguments.last ?? ""
        XCTAssertNotNil(Data(base64Encoded: encoded))
        XCTAssertFalse(encoded.contains("\""), "nothing left to re-parse: \(encoded)")
        XCTAssertFalse(encoded.contains(" "))
        XCTAssertFalse(encoded.contains("\\"))
    }

    func testEncodingIsUtf16LittleEndianAsPowershellExpects() {
        XCTAssertEqual(
            PowerShellDialog.encoded("Hi"),
            Data([0x48, 0x00, 0x69, 0x00]).base64EncodedString()
        )
        XCTAssertEqual(PowerShellDialog.encoded("я"), Data([0x4F, 0x04]).base64EncodedString())
    }
}
