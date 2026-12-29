import XCTest

@testable import kmap

final class WSLPathsTests: XCTestCase {
    func testADriveLetterBecomesAMountPointAndBack() {
        XCTAssertEqual(
            WSLPaths.windowsPath(byDefault: "/mnt/e/Garmin/x.img"),
            #"E:\Garmin\x.img"#
        )
        XCTAssertEqual(WSLPaths.linuxPath(byDefault: #"E:\Garmin\x.img"#), "/mnt/e/Garmin/x.img")
    }

    func testTheDriveLetterIsUppercasedGoingOutAndLowercasedComingBack() {
        // The mount point of E: is /mnt/e.
        XCTAssertEqual(WSLPaths.windowsPath(byDefault: "/mnt/c/Users"), #"C:\Users"#)
        XCTAssertEqual(WSLPaths.linuxPath(byDefault: #"C:\Users"#), "/mnt/c/Users")
    }

    func testTheRootOfADriveHasNothingAfterTheBackslash() {
        XCTAssertEqual(WSLPaths.windowsPath(byDefault: "/mnt/e"), #"E:\"#)
        XCTAssertEqual(WSLPaths.linuxPath(byDefault: #"E:\"#), "/mnt/e/")
    }

    func testSpacesAndCyrillicSurviveBothDirections() {
        let linux = "/mnt/e/Garmin/Карты Региона/style.typ"
        let windows = #"E:\Garmin\Карты Региона\style.typ"#
        XCTAssertEqual(WSLPaths.windowsPath(byDefault: linux), windows)
        XCTAssertEqual(WSLPaths.linuxPath(byDefault: windows), linux)
    }

    func testSomewhereWindowsCannotReachHasNoWindowsPath() {
        XCTAssertNil(WSLPaths.windowsPath(byDefault: "/home/k/.kmap/work"))
        XCTAssertNil(WSLPaths.windowsPath(byDefault: "/mnt"))
        XCTAssertNil(
            WSLPaths.windowsPath(byDefault: "/mnt/wsl/instance"),
            "a multi-letter name under /mnt is not a drive"
        )
    }

    func testSomethingThatIsNotAWindowsPathHasNoLinuxPath() {
        XCTAssertNil(WSLPaths.linuxPath(byDefault: #"\\server\share\map.typ"#))
        XCTAssertNil(WSLPaths.linuxPath(byDefault: "Documents"))
        XCTAssertNil(WSLPaths.linuxPath(byDefault: ""))
        XCTAssertNil(WSLPaths.linuxPath(byDefault: "4:\\x"), "a digit is not a drive letter")
    }

    /// For a file of the distribution Windows gives a share, which only wslpath translates.
    func testAPickInsideTheDistributionIsAskedOfWslpath() {
        let share = #"\\wsl.localhost\Ubuntu\home\u\maps"#
        XCTAssertEqual(
            WSLPaths.linuxPath(
                fromWindows: share,
                which: { _ in "/usr/bin/wslpath" },
                runner: { _, arguments in
                    arguments == ["-u", share] ? "/home/u/maps\n" : nil
                }
            ),
            "/home/u/maps"
        )
        // Without wslpath a drive letter is translated and a share is not.
        XCTAssertEqual(WSLPaths.linuxPath(fromWindows: #"E:\x"#, which: { _ in nil }), "/mnt/e/x")
        XCTAssertNil(WSLPaths.linuxPath(fromWindows: share, which: { _ in nil }))
        // An error from wslpath is not a path.
        XCTAssertEqual(
            WSLPaths.linuxPath(
                fromWindows: #"E:\x"#,
                which: { _ in "/usr/bin/wslpath" },
                runner: { _, _ in "wslpath: E:\\x: Invalid argument" }
            ),
            "/mnt/e/x"
        )
    }

    #if !os(Windows)
    func testAWslpathThatFailsIsNotTakenAtItsWord() {
        // For a drive that is not mounted wslpath prints an error that begins with a path:
        // "/usr/bin/wslpath: ...".
        XCTAssertEqual(
            WSLPaths.linuxPath(fromWindows: #"E:\Garmin\style.typ"#, which: { _ in TestShell.path }),
            "/mnt/e/Garmin/style.typ"
        )
        XCTAssertNil(WSLPaths.linuxPath(fromWindows: #"\\server\share\map.typ"#, which: { _ in TestShell.path }))
    }
    #endif
}
