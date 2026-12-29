import XCTest

@testable import kmap

/// An install must not wait for a password: a prompt is not seen behind the interface.
final class PackageManagerTests: XCTestCase {
    func testTheDistributionsOwnManagerIsPreferredOverAnythingElseInstalled() {
        // Homebrew may be on Linux too, but the manager of the distribution goes first.
        let found = PackageManager.detect(
            on: .linux,
            which: {
                ["apt-get", "brew"].contains($0) ? "/usr/bin/" + $0 : nil
            }
        )
        XCTAssertEqual(found, .apt)
    }

    func testAMacPrefersHomebrewBecauseItIsTheOneThatDoesNotNeedRoot() {
        let found = PackageManager.detect(on: .macOS, which: { "/opt/homebrew/bin/" + $0 })
        XCTAssertEqual(found, .homebrew)
    }

    func testEachDistributionFindsItsOwn() {
        // winget installs programs of Windows and is seen from Linux only through WSL.
        for manager in PackageManager.allCases where manager != .winget {
            let found = PackageManager.detect(
                on: .linux,
                which: { $0 == manager.binary ? "/usr/bin/" + $0 : nil }
            )
            XCTAssertEqual(found, manager, "looking for \(manager.binary)")
        }
        XCTAssertNil(
            PackageManager.detect(
                on: .linux,
                which: { $0 == "winget" ? "/mnt/c/winget.exe" : nil }
            )
        )
    }

    func testWslIsJustLinuxHere() {
        // The manager of the distribution in WSL.
        let found = PackageManager.detect(
            on: .wsl,
            which: { $0 == "pacman" ? "/usr/bin/pacman" : nil }
        )
        XCTAssertEqual(found, .pacman)
    }

    func testAMachineWithNoneOfThemIsNoneOfThem() {
        XCTAssertNil(PackageManager.detect(on: .linux, which: { _ in nil }))
    }

    func testTheJavaPackageIsNamedTheWayEachDistributionNamesIt() {
        XCTAssertEqual(PackageManager.homebrew.packages(for: .java), ["openjdk"])
        XCTAssertEqual(PackageManager.apt.packages(for: .java), ["default-jdk"])
        XCTAssertEqual(PackageManager.pacman.packages(for: .java), ["jdk-openjdk"])
        XCTAssertEqual(PackageManager.zypper.packages(for: .java), ["java-openjdk-devel"])
    }

    func testEveryManagerHasANameForEveryThingKmapNeeds() {
        for manager in PackageManager.allCases {
            for need in [PackageNeed.java, .unzip] {
                // Windows unpacks a zip itself. Elsewhere there must be a package.
                if manager == .winget, need == .unzip {
                    XCTAssertNil(manager.packages(for: need))
                    continue
                }
                XCTAssertNotNil(
                    manager.packages(for: need),
                    "\(manager.binary) has no name for \(need)"
                )
            }
        }
    }

    func testWindowsHasTheOneManagerAndDoesNotGoLookingForApt() {
        XCTAssertEqual(PackageManager.detect(on: .windows, which: { _ in "found" }), .winget)
        // On Windows other managers do not count.
        XCTAssertEqual(
            PackageManager.detect(
                on: .windows,
                which: { $0 == "winget" ? #"C:\w\winget.exe"# : "x" }
            ),
            .winget
        )
    }

    func testAWindowsWithoutWingetSaysSoRatherThanNamingSomethingElse() {
        // Without App Installer there is no manager, and the command is printed.
        XCTAssertNil(PackageManager.detect(on: .windows, which: { _ in nil }))
    }

    func testWingetIsAskedByPublisherAndProductRatherThanByFilename() {
        // winget has names of its own.
        XCTAssertEqual(PackageManager.winget.packages(for: .java), ["Microsoft.OpenJDK.21"])
        XCTAssertNil(PackageManager.winget.packages(for: .unzip))
        let arguments = PackageManager.winget.installArguments(PackageManager.winget.packages(for: .java) ?? [])
        XCTAssertEqual(arguments.last, "Microsoft.OpenJDK.21")
        XCTAssertEqual(
            arguments[arguments.count - 2],
            "--id",
            "the id has to be introduced as one, or winget searches names"
        )
    }

    func testWingetIsToldNotToStopAndAskAnything() {
        // The stdin is /dev/null, so the 2 prompts of the installer would hang.
        let arguments = PackageManager.winget.installArguments(["Microsoft.OpenJDK.21"])
        for flag in [
            "--silent", "--disable-interactivity",
            "--accept-package-agreements", "--accept-source-agreements"
        ] {
            XCTAssertTrue(arguments.contains(flag), "winget is missing \(flag)")
        }
    }

    func testEveryManagerIsInvokedInAWayThatCannotStopAndAsk() {
        // The stdin is /dev/null, so a manager that asks would hang.
        let confirmations: [PackageManager: String] = [
            .apt: "-y", .dnf: "-y", .yum: "-y",
            .pacman: "--noconfirm", .zypper: "--non-interactive",
            .apk: "--no-cache", .xbps: "-Sy"
        ]
        for (manager, flag) in confirmations {
            XCTAssertTrue(
                manager.installArguments(["x"]).contains(flag),
                "\(manager.binary) is missing \(flag)"
            )
        }
    }
}
