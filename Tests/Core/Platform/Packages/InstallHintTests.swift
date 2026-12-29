import XCTest

@testable import kmap

/// The command is that of the package manager of the machine.
final class InstallHintTests: XCTestCase {
    func testTheInstallAdviceNamesTheManagerThisMachineActuallyHas() {
        XCTAssertEqual(
            InstallHint.text(for: .java, manager: .homebrew, privilege: .direct),
            "brew install openjdk"
        )
        XCTAssertEqual(
            InstallHint.text(for: .java, manager: .apt, privilege: .wouldAsk),
            "sudo apt install -y --no-install-recommends default-jdk"
        )
        XCTAssertEqual(
            InstallHint.text(for: .java, manager: .pacman, privilege: .wouldAsk),
            "sudo pacman -S --needed --noconfirm jdk-openjdk"
        )
        XCTAssertFalse(
            InstallHint.text(for: .unzip, manager: .apt, privilege: .wouldAsk)
                .contains("brew")
        )
    }

    func testWindowsAdviceIsAWingetLineWithNoSudoInFrontOfIt() {
        let hint = InstallHint.text(for: .java, manager: .winget, privilege: .direct)
        XCTAssertTrue(hint.hasPrefix("winget install"), hint)
        XCTAssertTrue(hint.contains("Microsoft.OpenJDK.21"), hint)
        XCTAssertFalse(hint.contains("sudo"), hint)
    }

    func testAMachineWithNoManagerAtAllIsSentSomewhereItCanActuallyGetIt() {
        // Without a manager there is an address for the download.
        let hint = InstallHint.text(for: .java, manager: nil)
        XCTAssertFalse(hint.contains("apt"))
        XCTAssertFalse(hint.contains("brew"))
        XCTAssertTrue(hint.contains("adoptium.net"), hint)
    }

    func testAManagerThatDoesNotCarryItIsTheSameAsNoManager() {
        // Windows opens a zip itself, so winget has no unzip, and the hint is a sentence.
        let hint = InstallHint.text(for: .unzip, manager: .winget, privilege: .direct)
        XCTAssertFalse(hint.contains("winget"), hint)
    }
}
