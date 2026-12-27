import XCTest

@testable import kmap

final class FerrataEndRemovalTests: RuleTestCase {
    func testTheIconGoesAtAnyZoomUnlessAimedByHandOrBySheet() throws {
        let peak = "natural=peak [0x6616 resolution 22]\n"
        let aimed =
            "kmap:ferrata_end=yes [0x2c0e resolution 22 continue]  \(RuleReassignment.mark)0x660a\n"
            + "kmap:ferrata_end=yes [0x11002 resolution 22 continue]  \(RuleReassignment.sheetMark)\n"
        try files.write("kmap:ferrata_end=yes [0x660a resolution 23 continue]\n" + aimed + peak, to: "points")
        try FerrataEndRemoval().apply(to: files)
        XCTAssertEqual(try read("points"), aimed + peak)
    }
}
