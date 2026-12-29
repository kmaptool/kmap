import XCTest

@testable import kmap

/// macOS, Windows and WSL select the file. Linux opens its folder, as `xdg-open` cannot select.
final class FileRevealTests: XCTestCase {
    private let mapFile = URL(fileURLWithPath: "/home/k/Garmin/kmap/2026-08-27/region-a.img")

    func testAMacSelectsTheFileInsideItsFolder() {
        let command = FileReveal.command(
            for: mapFile,
            on: .macOS,
            which: { "/usr/bin/" + $0 }
        )
        XCTAssertEqual(command?.executable, "/usr/bin/open")
        XCTAssertEqual(command?.arguments, ["-R", mapFile.path])
    }

    func testLinuxOpensTheFolderBecauseXdgOpenCannotSelectAnything() {
        // xdg-open on the file would start the program for .img.
        let command = FileReveal.command(
            for: mapFile,
            on: .linux,
            which: { $0 == "xdg-open" ? "/usr/bin/xdg-open" : nil }
        )
        XCTAssertEqual(command?.executable, "/usr/bin/xdg-open")
        XCTAssertEqual(command?.arguments, ["/home/k/Garmin/kmap/2026-08-27"])
    }

    func testLinuxWithNoOpenerAtAllOffersNothing() {
        // The key is left out of the footer.
        XCTAssertNil(FileReveal.command(for: mapFile, on: .linux, which: { _ in nil }))
    }

    func testWslDrivesWindowsExplorerAndSelectsTheFile() {
        let onDrive = URL(fileURLWithPath: "/mnt/e/Garmin/region-a.img")
        let command = FileReveal.command(
            for: onDrive,
            on: .wsl,
            which: {
                $0 == "explorer.exe"
                    ? "/mnt/c/Windows/explorer.exe" : nil
            }
        )
        XCTAssertEqual(command?.executable, "/mnt/c/Windows/explorer.exe")
        // 1 argument, without a space after the comma: with 2 explorer.exe opens Documents.
        XCTAssertEqual(command?.arguments, [#"/select,E:\Garmin\region-a.img"#])
    }

    func testWslFallsBackToTheLinuxOpenerForAFileWindowsCannotSee() {
        // A file of the distribution, without wslpath.
        let command = FileReveal.command(
            for: mapFile,
            on: .wsl,
            which: {
                switch $0 {
                case "explorer.exe": return "/mnt/c/Windows/explorer.exe"
                case "xdg-open": return "/usr/bin/xdg-open"
                default: return nil
                }
            }
        )
        XCTAssertEqual(command?.executable, "/usr/bin/xdg-open")
    }

    func testWindowsAsksTheSameExplorerWithNothingToTranslateOnTheWay() {
        let onDrive = URL(fileURLWithPath: #"E:\Garmin\region-a.img"#)
        let command = FileReveal.command(
            for: onDrive,
            on: .windows,
            which: {
                $0 == "explorer.exe"
                    ? #"C:\Windows\explorer.exe"# : nil
            }
        )
        XCTAssertEqual(command?.executable, #"C:\Windows\explorer.exe"#)
        // explorer.exe needs `nativePath`. On other systems a drive letter is a relative name, so
        // only the end is compared.
        XCTAssertEqual(command?.arguments.first?.hasPrefix("/select,"), true)
        XCTAssertEqual(command?.arguments.count, 1)
        XCTAssertEqual(command?.arguments.first?.hasSuffix(onDrive.nativePath), true)
    }

    func testWindowsWithoutExplorerOffersNothingRatherThanAnEmptyCommand() {
        // The key is left out of the footer.
        XCTAssertNil(
            FileReveal.command(
                for: URL(fileURLWithPath: #"E:\x.img"#),
                on: .windows,
                which: { _ in nil }
            )
        )
    }

    func testTheRevealKeyIsCalledWhatThatMachineCallsIt() {
        XCTAssertEqual(FileReveal.label(on: .macOS), t("reveal in Finder"))
        XCTAssertEqual(FileReveal.label(on: .wsl), t("show in Explorer"))
        XCTAssertEqual(FileReveal.label(on: .windows), t("show in Explorer"))
        XCTAssertEqual(
            FileReveal.label(on: .linux),
            t("open the folder"),
            "xdg-open opens the folder, so the label may not promise more"
        )
    }
}
