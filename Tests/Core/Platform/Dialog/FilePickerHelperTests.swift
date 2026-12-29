import XCTest

@testable import kmap

final class FilePickerHelperTests: XCTestCase {
    private let everything: (String) -> Bool = { _ in true }
    private let nothing: (String) -> Bool = { _ in false }

    func testAMacAlwaysHasOsascript() {
        let found = FilePickerHelper.find(on: .macOS, environment: [:], exists: everything)
        XCTAssertEqual(found?.dialect, .osascript)
        XCTAssertEqual(found?.path, "/usr/bin/osascript")
        XCTAssertNil(FilePickerHelper.find(on: .macOS, environment: [:], exists: nothing))
    }

    func testLinuxNeedsADisplayBeforeItLooksForOne() {
        // Without a display a dialog hangs and then fails.
        XCTAssertNil(
            FilePickerHelper.find(
                on: .linux,
                environment: ["PATH": "/usr/bin"],
                exists: everything
            )
        )
    }

    func testTheFirstOfTheThreeInstalledWins() {
        let environment = ["DISPLAY": ":0", "PATH": "/opt/bin:/usr/bin"]
        let onlyKdialog = FilePickerHelper.find(
            on: .linux,
            environment: environment,
            exists: { $0.hasSuffix("kdialog") }
        )
        XCTAssertEqual(onlyKdialog?.dialect, .kdialog)
        XCTAssertEqual(onlyKdialog?.path, "/opt/bin/kdialog")
        XCTAssertNil(
            FilePickerHelper.find(
                on: .linux,
                environment: environment,
                exists: nothing
            )
        )
    }

    func testWaylandCountsAsADisplay() {
        let found = FilePickerHelper.find(
            on: .linux,
            environment: [
                "WAYLAND_DISPLAY": "wayland-0",
                "PATH": "/usr/bin"
            ],
            exists: { $0.hasSuffix("zenity") }
        )
        XCTAssertEqual(found?.dialect, .zenity)
    }

    func testWslReachesForWindowsOwnDialogAndNeedsNoDisplayToDoIt() {
        // The desktop is that of Windows, and powershell.exe is there while interop is on.
        let found = FilePickerHelper.find(
            on: .wsl,
            environment: ["PATH": "/usr/bin:/mnt/c/Windows/System32"],
            exists: { $0 == "/mnt/c/Windows/System32/powershell.exe" }
        )
        XCTAssertEqual(found?.dialect, .powershell)
        XCTAssertEqual(
            found?.path,
            "/mnt/c/Windows/System32/powershell.exe",
            "found where PATH says it is, rather than at a name guessed here"
        )
    }

    func testWslFallsBackToALinuxDialogWhenInteropIsOff() {
        // Interop may be off in wsl.conf while WSLg gives a desktop.
        let found = FilePickerHelper.find(
            on: .wsl,
            environment: ["DISPLAY": ":0", "PATH": "/usr/bin"],
            exists: { $0.hasSuffix("zenity") }
        )
        XCTAssertEqual(found?.dialect, .zenity)
    }

    func testWslWithNeitherOffersNothingRatherThanSomethingThatHangs() {
        // The key is left out then.
        XCTAssertNil(
            FilePickerHelper.find(
                on: .wsl,
                environment: ["PATH": "/usr/bin"],
                exists: nothing
            )
        )
    }
}
