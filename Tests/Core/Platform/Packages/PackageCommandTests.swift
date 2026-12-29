import XCTest

@testable import kmap

final class PackageCommandTests: XCTestCase {
    func testWingetInstallsWithoutRootBecauseThereIsNoSuchThingOnWindows() {
        let privilege = Privilege.forInstalling(
            with: .winget,
            isRoot: false,
            hasSudo: false,
            sudoIsPasswordless: false
        )
        XCTAssertEqual(privilege, .direct)
        let command = PackageCommand.install(.java, with: .winget, privilege: privilege)
        XCTAssertEqual(command?.executable, "winget")
        XCTAssertEqual(command?.runnable, true)
        XCTAssertFalse(command?.arguments.contains("sudo") ?? true)
    }

    func testHomebrewNeedsNothingSpecialBecauseItRefusesToBeRoot() {
        let privilege = Privilege.forInstalling(
            with: .homebrew,
            isRoot: false,
            hasSudo: false,
            sudoIsPasswordless: false
        )
        XCTAssertEqual(privilege, .direct)
        let command = PackageCommand.install(.java, with: .homebrew, privilege: privilege)
        XCTAssertEqual(command?.executable, "brew")
        XCTAssertTrue(command?.runnable == true)
    }

    func testPasswordlessSudoIsUsedAndSaysSoInTheCommand() {
        let privilege = Privilege.forInstalling(
            with: .apt,
            isRoot: false,
            hasSudo: true,
            sudoIsPasswordless: true
        )
        XCTAssertEqual(privilege, .passwordlessSudo)
        let command = PackageCommand.install(.java, with: .apt, privilege: privilege)
        XCTAssertEqual(command?.executable, "sudo")
        // sudo clears the environment, so the variable for apt goes through env.
        XCTAssertEqual(command?.arguments.prefix(3), ["env", "DEBIAN_FRONTEND=noninteractive", "apt-get"])
        XCTAssertTrue(command?.runnable == true)
        XCTAssertEqual(
            PackageCommand.refresh(.apt, privilege: privilege)?.arguments,
            ["env", "DEBIAN_FRONTEND=noninteractive", "apt-get", "update"]
        )
        XCTAssertNil(PackageCommand.refresh(.dnf, privilege: privilege))
    }

    func testSudoThatWouldAskIsNotRunAtAll() {
        // A prompt would not be seen behind the interface.
        let privilege = Privilege.forInstalling(
            with: .apt,
            isRoot: false,
            hasSudo: true,
            sudoIsPasswordless: false
        )
        XCTAssertEqual(privilege, .wouldAsk)
        XCTAssertFalse(privilege.canRunUnattended)
        XCTAssertFalse(
            PackageCommand.install(.java, with: .apt, privilege: privilege)?.runnable
                ?? true
        )
    }

    func testTheSpokenCommandIsWhatSomebodyWouldActuallyType() {
        XCTAssertEqual(
            PackageCommand.spoken(.java, with: .apt, privilege: .wouldAsk),
            "sudo apt install -y --no-install-recommends default-jdk"
        )
        XCTAssertEqual(
            PackageCommand.spoken(.java, with: .homebrew, privilege: .direct),
            "brew install openjdk"
        )
        XCTAssertEqual(
            PackageCommand.spoken(.unzip, with: .apk, privilege: .direct),
            "apk add --no-cache unzip"
        )
    }

    func testItSaysAptRatherThanAptGetBecauseThatIsWhatPeopleType() {
        // apt-get has the stable interface. The name on the screen is apt.
        XCTAssertEqual(PackageManager.apt.binary, "apt-get")
        XCTAssertEqual(PackageManager.apt.spokenName, "apt")
        XCTAssertTrue(
            PackageCommand.spoken(.unzip, with: .apt, privilege: .direct)?
                .hasPrefix("apt install") == true
        )
    }

    func testRootIsNotSuggestedWhereItIsNotNeeded() {
        XCTAssertFalse(
            PackageCommand.spoken(.java, with: .homebrew, privilege: .direct)?
                .contains("sudo") ?? true
        )
        XCTAssertFalse(
            PackageCommand.spoken(.java, with: .apt, privilege: .direct)?
                .contains("sudo") ?? true,
            "already root, so nothing to elevate"
        )
    }
}
