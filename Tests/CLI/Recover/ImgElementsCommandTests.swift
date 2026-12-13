import XCTest

@testable import kmap

final class ImgElementsCommandTests: XCTestCase {
    private func refusal(_ flags: String...) -> String {
        var code: Int32 = 0
        let written = CLICapture.of {
            code = ImgElementsCommand(arguments: ["absent.img", "--out=absent.bin"] + flags).run()
        }
        XCTAssertEqual(code, CLIExit.refused, "\(flags)")
        return written.error
    }

    /// Dropped, the dump would be of the whole map.
    func testAGroundOrAResolutionThatIsNoneIsRefused() {
        XCTAssertEqual(
            refusal("--ground=42,z,1,43,2"),
            "--ground=42,z,1,43,2 is not a box in degrees: S,W,N,E with S < N and W < E\n"
        )
        XCTAssertEqual(
            refusal("--ground=42,1,43,2", "--ground=x"),
            "--ground=x is not a box in degrees: S,W,N,E with S < N and W < E\n"
        )
        for resolution in ["20.5", "25", "-1", "x"] {
            XCTAssertEqual(refusal("--res=\(resolution)"), "--res must be a resolution, 0 to 24\n", resolution)
        }
    }

    func testAGroundOver180IsIts2Sides() {
        XCTAssertEqual(ImgElementsCommand.grounds(of: []).map(\.minLon), [-180])
        let fiji = BBox(minLon: 176, minLat: -20, maxLon: 183, maxLat: -12)
        XCTAssertEqual(ImgElementsCommand.grounds(of: [fiji]).map(\.minLon), [176, -180])
    }
}
