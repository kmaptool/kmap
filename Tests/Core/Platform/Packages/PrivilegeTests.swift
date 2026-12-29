import XCTest

@testable import kmap

final class PrivilegeTests: XCTestCase {
    func testAlreadyBeingRootIsEnough() {
        // As in a container.
        XCTAssertEqual(
            Privilege.forInstalling(
                with: .apt,
                isRoot: true,
                hasSudo: false,
                sudoIsPasswordless: false
            ),
            .direct
        )
    }

    func testNoSudoAtAllIsTheSameAsSudoThatWouldAsk() {
        XCTAssertEqual(
            Privilege.forInstalling(
                with: .dnf,
                isRoot: false,
                hasSudo: false,
                sudoIsPasswordless: true
            ),
            .wouldAsk
        )
    }

    func testTheSudoProbeItselfCannotBecomeThePromptItIsCheckingFor() {
        // `-n` makes sudo fail, not ask.
        var asked: [String] = []
        _ = Privilege.sudoIsPasswordless(runner: { _, arguments in
            asked = arguments
            return 1
        })
        if !asked.isEmpty { XCTAssertEqual(asked.first, "-n") }
    }
}
