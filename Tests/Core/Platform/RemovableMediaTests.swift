import XCTest

@testable import kmap

final class RemovableMediaTests: XCTestCase {
    func testAMacLooksInTheOnePlaceAMacPutsThem() {
        XCTAssertEqual(RemovableMedia.roots(.macOS, environment: [:]), ["/Volumes"])
    }

    func testLinuxLooksWhereEachKindOfDesktopMountsThings() {
        let roots = RemovableMedia.roots(.linux, environment: ["USER": "user"])
        XCTAssertEqual(roots.first, "/media/user", "udisks2 on a desktop")
        XCTAssertTrue(roots.contains("/run/media/user"), "systemd-based distributions")
        XCTAssertTrue(roots.contains("/media"))
        XCTAssertTrue(roots.contains("/mnt"), "and wherever somebody mounted it by hand")
    }

    func testWslLooksAtTheWindowsDrivesBecauseThatIsWhereTheDeviceIs() {
        // E: of Windows is /mnt/e in WSL.
        XCTAssertTrue(RemovableMedia.roots(.wsl, environment: [:]).contains("/mnt"))
    }

    func testEveryMountedVolumeIsOfferedOnceAndHiddenOnesAreNot() {
        let volumes = RemovableMedia.volumes(
            .wsl,
            environment: [:],
            contents: { root in
                root == "/mnt" ? ["c", "e", ".hidden", "wsl"] : []
            }
        )
        XCTAssertEqual(volumes.map(\.path), ["/mnt/c", "/mnt/e", "/mnt/wsl"])
    }

    func testTheSameDirectoryReachedTwiceIsOfferedOnce() {
        // /media and /media/<user> overlap on some desktops.
        let volumes = RemovableMedia.volumes(
            .linux,
            environment: ["USER": "k"],
            contents: { root in
                root == "/media/k" || root == "/media" ? ["GARMIN"] : []
            }
        )
        XCTAssertEqual(volumes.map(\.path), ["/media/k/GARMIN", "/media/GARMIN"])
    }

    // MARK: Windows has no directory of volumes, it has letters

    func testWindowsOffersTheDriveLettersThatAnswerAndNoOthers() {
        let drives = RemovableMedia.windowsDrives(exists: { $0 == #"C:\"# || $0 == #"E:\"# })
        XCTAssertEqual(drives, [#"C:\"#, #"E:\"#])
    }

    func testTheFloppyLettersAreNotAsked() {
        // A check of an empty A: opens the dialog "insert a disk".
        var asked: [String] = []
        _ = RemovableMedia.windowsDrives(exists: {
            asked.append($0); return false
        })
        XCTAssertFalse(asked.contains(#"A:\"#))
        XCTAssertFalse(asked.contains(#"B:\"#))
        XCTAssertEqual(asked.count, 24, "C through Z")
    }

    func testWindowsListsNoRootsBecauseThereIsNothingToListTheContentsOf() {
        XCTAssertEqual(RemovableMedia.roots(.windows, environment: [:]), [])
        // By drive letters, not by a list of the folder.
        let volumes = RemovableMedia.volumes(
            .windows,
            environment: [:],
            contents: { _ in
                XCTFail("nothing to enumerate on Windows")
                return []
            },
            exists: { $0 == #"E:\"# }
        )
        XCTAssertEqual(volumes.count, 1)
    }
}
