import XCTest

@testable import kmap

final class BuildStageTests: XCTestCase {
    func testANewPieceOfWorkStartsTheBarAgain() {
        var stage = BuildStage(id: .download)
        stage.status = .running
        stage.advance(to: 1)  // the cached copy was verified
        XCTAssertEqual(stage.fraction, 1)

        stage.fraction = nil  // what beginPhase does
        stage.advance(to: 0.01)  // the fresh download starts
        XCTAssertEqual(
            stage.fraction ?? 1,
            0.01,
            accuracy: 0.001,
            "a new piece of work counts from its own beginning"
        )
    }

    func testWithinOnePieceOfWorkItStillOnlyAdvances() {
        var stage = BuildStage(id: .download)
        stage.status = .running
        stage.advance(to: 0.5)
        stage.advance(to: 0.2)
        XCTAssertEqual(stage.fraction ?? 0, 0.5, accuracy: 0.001)
    }
}
