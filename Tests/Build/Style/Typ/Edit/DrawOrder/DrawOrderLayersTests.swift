import XCTest

@testable import kmap

final class DrawOrderLayersTests: XCTestCase {
    private func levels(in text: String) -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: TypSource.parse(text).drawOrder.map { ($0.code, $0.level) })
    }

    func testATableAlreadyInThatOrderIsLeftAlone() {
        let arranged = [
            "[_drawOrder]", "Type=0x027,1", "Type=0x055,2", "Type=0x010,3", "Type=0x059,4", "Type=0x050,5",
            "[end]"
        ]
        var lines = arranged
        XCTAssertFalse(
            DrawOrderLayers.layWoodsOverTints(&lines, tints: [0x10, 0x03], woods: [0x59, 0x50], covers: [0x55])
        )
        XCTAssertEqual(lines, arranged)
    }

    /// Over the open ground and no further.
    func testTintsUnderOpenGroundComeUpOverIt() {
        var lines = [
            "[_drawOrder]", "Type=0x027,1", "Type=0x010,2", "Type=0x059,3", "Type=0x050,4", "Type=0x055,4",
            "Type=0x056,5", "[end]"
        ]
        XCTAssertTrue(DrawOrderLayers.layWoodsOverTints(&lines, tints: [0x10], woods: [0x59, 0x50], covers: [0x55]))
        let order = levels(in: lines.joined(separator: "\n"))
        XCTAssertEqual(order[0x55], 4)
        XCTAssertEqual(order[0x10], 5)
        XCTAssertEqual(order[0x59], 6)
        XCTAssertEqual(order[0x50], 7)
        XCTAssertEqual(order[0x56], 8, "bare rock stays over the wood")
    }

    /// In a TYP from Windows split at LF each line ends with CR.
    func testATableWithCarriageReturnsIsStillRead() {
        var lines = ["[_drawOrder]", "Type=0x027,1", "Type=0x059,2", "Type=0x010,3", "[end]"].map { $0 + "\r" }
        XCTAssertTrue(DrawOrderLayers.layWoodsOverTints(&lines, tints: [0x10], woods: [0x59], covers: [0x55]))
    }

    func testWithoutOpenGroundTheWoodStillGoesOverTheTint() {
        var lines = ["[_drawOrder]", "Type=0x027,1", "Type=0x059,2", "Type=0x010,3", "Type=0x013,4", "[end]"]
        XCTAssertTrue(DrawOrderLayers.layWoodsOverTints(&lines, tints: [0x10], woods: [0x59], covers: [0x55]))
        let order = levels(in: lines.joined(separator: "\n"))
        XCTAssertEqual(order[0x27], 1)
        XCTAssertEqual(order[0x10], 2)
        XCTAssertEqual(order[0x59], 3)
        XCTAssertEqual(order[0x13], 6)
    }

    func testATableWithoutAWoodOrATintIsNotTouched() {
        let bare = ["[_drawOrder]", "Type=0x027,1", "Type=0x010,2", "[end]"]
        var lines = bare
        XCTAssertFalse(DrawOrderLayers.layWoodsOverTints(&lines, tints: [0x10], woods: [0x59], covers: [0x55]))
        XCTAssertEqual(lines, bare)
    }

    /// What was over the woods moves up.
    func testCopiesStandOnTheirStepsOverTheWoods() {
        var lines = [
            "[_drawOrder]", "Type=0x027,1", "Type=0x059,2", "Type=0x050,3", "Type=0x013,4", "[end]"
        ]
        XCTAssertTrue(DrawOrderLayers.layOverWoods(&lines, lifted: [(0x5c, 0), (0x5d, 1)], woods: [0x59, 0x50]))
        let order = levels(in: lines.joined(separator: "\n"))
        XCTAssertEqual(order[0x50], 3)
        XCTAssertEqual(order[0x5c], 4)
        XCTAssertEqual(order[0x5d], 5)
        XCTAssertEqual(order[0x13], 6)
    }

    func testALevelThatMkgmapCannotReadIsNoLevel() {
        var lines = [
            "[_drawOrder]", "Type=0x4b,9223372036854775807", "Type=0x10,1", "Type=0x50,1", "Type=0x55,2", "[end]"
        ]
        XCTAssertTrue(DrawOrderLayers.layWoodsOverTints(&lines, tints: [0x10], woods: [0x50], covers: [0x55]))
        XCTAssertTrue(DrawOrderLayers.layOverWoods(&lines, lifted: [(0x5c, 0)], woods: [0x50]))
    }
}
