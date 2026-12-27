import XCTest

@testable import kmap

final class NumberBallotTests: XCTestCase {
    func testMostOfTheObjectsSettleANumber() {
        XCTAssertEqual(verdict(picture: 5, bare: 10), .picture)
        XCTAssertEqual(verdict(picture: 4, bare: 10), .bare)
        XCTAssertEqual(verdict(bare: 1), .bare)
        XCTAssertEqual(verdict(picture: 2, bare: 2, unknown: 9), .unknown)
        XCTAssertEqual(verdict(picture: 3, bare: 2, unknown: 9), .picture)
        XCTAssertEqual(verdict(unknown: 1), .unknown)
    }

    func testTheObjectsOfTheNumberItselfGoFirst() {
        var ballot = NumberBallot()
        ballot.add(.bare, 900, isOwn: false)
        ballot.add(.picture, 3, isOwn: true)
        XCTAssertEqual(ballot.verdict, .picture)
        ballot.add(.bare, 7, isOwn: true)
        XCTAssertEqual(ballot.verdict, .bare)
        ballot.add(.unknown, 21, isOwn: false)
        XCTAssertEqual(ballot.verdict, .unknown)
    }

    private func verdict(picture: Double = 0, bare: Double = 0, unknown: Double = 0) -> BallotVerdict {
        var ballot = NumberBallot()
        ballot.add(.picture, picture, isOwn: false)
        ballot.add(.bare, bare, isOwn: false)
        ballot.add(.unknown, unknown, isOwn: false)
        return ballot.verdict
    }
}
