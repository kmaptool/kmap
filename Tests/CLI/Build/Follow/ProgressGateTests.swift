import XCTest

@testable import kmap

final class ProgressGateTests: XCTestCase {
    func testAStageBarMovingByAPercentSpeaks() {
        var gate = ProgressGate()
        XCTAssertTrue(gate.speaks(stage: "compile", fraction: 0, overall: 0.7, detail: "0/13"))
        XCTAssertTrue(gate.speaks(stage: "compile", fraction: 0.02, overall: 0.7, detail: "0/13"))
    }

    func testAnUnchangedPollStaysSilent() {
        var gate = ProgressGate()
        _ = gate.speaks(stage: "split", fraction: nil, overall: 0.6, detail: "reading ways")
        XCTAssertFalse(
            gate.speaks(
                stage: "split",
                fraction: nil,
                overall: 0.6,
                detail: "reading ways"
            )
        )
    }

    func testADetailChangeAloneSpeaks() {
        var gate = ProgressGate()
        _ = gate.speaks(
            stage: "download",
            fraction: nil,
            overall: 0.09,
            detail: "verifying cached copy · 10%"
        )
        XCTAssertTrue(
            gate.speaks(
                stage: "download",
                fraction: nil,
                overall: 0.09,
                detail: "verifying cached copy · 20%"
            )
        )
    }

    func testTheWholeBuildsBarMovingSpeaks() {
        var gate = ProgressGate()
        _ = gate.speaks(stage: "download", fraction: nil, overall: 0.09, detail: "starting")
        XCTAssertTrue(
            gate.speaks(
                stage: "download",
                fraction: nil,
                overall: 0.24,
                detail: "starting"
            )
        )
    }
}
