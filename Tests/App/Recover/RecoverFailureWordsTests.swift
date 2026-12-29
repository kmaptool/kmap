import XCTest

@testable import kmap

final class RecoverFailureWordsTests: XCTestCase {
    func testANetworkErrorSaysWhatToDo() {
        let timedOut = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        XCTAssertEqual(
            RecoverFailureWords.of(timedOut),
            t("the download server did not answer in time — try again, or later if it is busy")
        )
        let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        XCTAssertEqual(
            RecoverFailureWords.of(offline),
            t("no connection to the download server — check the network and try again")
        )
    }

    func testRecoversOwnTroubleIsSaidInTheScreensWords() {
        XCTAssertEqual(
            RecoverFailureWords.of(RecoveryTrouble.noTiles),
            t("the file holds no map tiles — is it a Garmin .img?")
        )
        XCTAssertEqual(
            RecoverFailureWords.of(RecoveryTrouble.noElements),
            t("no map objects within the downloaded regions: the map file may be damaged")
        )
        let map = URL(fileURLWithPath: "/nowhere/map.img")
        XCTAssertEqual(
            RecoverFailureWords.of(RecoveryTrouble.noSuchMap(map)),
            t("no such map: %@", PathText.display(map))
        )
    }

    func testATroubleNamingAFlagSpeaksForItself() {
        let trouble = RecoveryTrouble.tooLittleGround(share: 0.1)
        XCTAssertEqual(RecoverFailureWords.of(trouble), ErrorWords.of(trouble))
    }
}
