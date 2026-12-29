import XCTest

@testable import kmap

final class GroundLayersTests: XCTestCase {
    func testAMeaningOnANumberOfItsOwnKeepsItsPlaceAmongTheGround() {
        for number in WidenedNumber.all where number.kind == .polygon {
            guard let was = number.was else { continue }
            if GroundLayers.openCovers.contains(was) { XCTAssertTrue(GroundLayers.openCovers.contains(number.now)) }
            guard let step = OpenGround.kinds.first(where: { $0.code == was })?.step else { continue }
            XCTAssertEqual(OpenGround.kinds.first { $0.code == number.now }?.step, step)
        }
    }
}
