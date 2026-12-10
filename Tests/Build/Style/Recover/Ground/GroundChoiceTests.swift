import XCTest

@testable import kmap

final class GroundChoiceTests: GroundTestCase {
    func testAMapTheSizeOfOneRegionReadsThatRegion() throws {
        XCTAssertEqual(try read(drawn([[33, 44.3, 36.6, 46.2]])), ["coastal"])
    }

    func testEveryRegionTheMapDrawsOnIsGroundToRead() throws {
        let ground = drawn([[33, 44.3, 36.6, 46.2], [40, 45, 44, 48]])
        let order = GroundChoice(drawn: ground, index: try index()).toRead()
        XCTAssertEqual(order.map(\.region.id), ["south", "coastal"])
        XCTAssertGreaterThan(order[0].share, order[1].share)
        XCTAssertEqual(order.map(\.share).reduce(0, +), 1, accuracy: 1e-9)
    }

    func testARegionStandsForTheGroundItsChildLeaves() throws {
        let ground = drawn([[60, 50, 80, 60]])
        let order = GroundChoice(drawn: ground, index: try index()).toRead()
        XCTAssertEqual(order.map(\.region.id), ["district", "enclave"])
        // Sampled: the enclave's 1 square degree of 200 catches 3 samples of 576.
        XCTAssertEqual(order[0].share, 0.995, accuracy: 0.001)
        XCTAssertEqual(order[1].share, 0.005, accuracy: 0.001)
        XCTAssertEqual(order[0].share + order[1].share, 1, accuracy: 1e-9)
        XCTAssertEqual(order[0].whole, 1, accuracy: 1e-9, "the enclave lies in its outline too")
        XCTAssertEqual(order[0].inside, 1, accuracy: 1e-9)
        XCTAssertTrue(order[0].standsAlone)
    }

    func testARegionTheMapNeedsOnlyInPartsIsNotReadWhole() throws {
        // The inland region with a margin on 3 sides: 54 square degrees of 70.
        let ground = drawn([[27, 55.5, 37, 62.5]])
        XCTAssertEqual(try read(ground), ["inland"])
        let named = GroundChoice(drawn: ground, index: try index()).toName()
        XCTAssertEqual(named.map(\.region.id), ["inland", "continent"])
        XCTAssertEqual(named[1].whole, 1, accuracy: 1e-9)
        // Sampled 20 to a side: 76 of 400 samples lie off the inland region.
        XCTAssertEqual(named[1].share, 0.19, accuracy: 1e-9)
        XCTAssertFalse(named[1].standsAlone)
    }

    func testGroundGoesToTheSmallestExtractOverItWhateverItsParent() throws {
        let ground = drawn([[23.5, 57.6, 26.8, 59.6]])
        XCTAssertEqual(try read(ground), ["neighbour"])
        let continent = try XCTUnwrap(
            GroundChoice(drawn: ground, index: try index()).extracts.first { $0.region.id == "continent" }
        )
        XCTAssertEqual(continent.share, 0)
        XCTAssertEqual(continent.whole, 1, accuracy: 1e-9)
    }

    func testGroundNoSmallerExtractHoldsGoesToTheOneAroundIt() throws {
        let order = GroundChoice(drawn: drawn([[100, 60, 110, 65]]), index: try index()).toRead()
        XCTAssertEqual(order.map(\.region.id), ["continent"])
        XCTAssertEqual(order[0].share, 1, accuracy: 1e-9)
    }

    func testAMapOverSeveralRegionsReadsEachForItsOwnGround() throws {
        XCTAssertEqual(Set(try read(drawn([[10, 43, 40, 50]]))), ["coastal", "south", "continent"])
    }

    func testGroundATileSpansWithNoDataOnItIsNotRead() throws {
        XCTAssertEqual(try read(drawn([[33, 44.3, 36.6, 46.2]], tiles: [[30, 43, 60, 50]])), ["coastal"])
    }

    func testGroundBetweenTheMapsPartsIsNotRead() throws {
        XCTAssertEqual(try read(drawn([[19.5, 54.3, 23, 55.5], [27, 56, 36, 62]])), ["inland", "exclave"])
    }

    func testAMapOvershootingItsRegionStillReadsThatRegion() throws {
        XCTAssertEqual(try read(drawn([[19.56, 54.27, 22.90, 55.42]])), ["exclave"])
    }

    func testABorderTileDoesNotMakeANeighbourIntoGround() throws {
        let spots: [DrawnSpot] = [
            .init(box: box([27, 56, 36, 62]), weight: 1000),  // the map's mass
            .init(box: box([26.8, 57, 27.5, 60]), weight: 2)  // a thin border tile
        ]
        let ground = DrawnGround(spots: spots, tiles: spots.map(\.box))
        XCTAssertEqual(try read(ground), ["inland"])
        XCTAssertTrue(
            GroundChoice(drawn: ground, index: try index()).toName().contains { $0.region.id == "neighbour" },
            "it holds a little of the map all the same"
        )
    }

    func testGroundDrawnOnThinlyIsOnlyNamed() throws {
        // 1 dense spot off every region, and a sparse one over the neighbour.
        let spots: [DrawnSpot] = [
            .init(box: box([0, 0, 1, 1]), weight: 1000), .init(box: box([23.5, 57.6, 26.8, 59.6]), weight: 1)
        ]
        let ground = DrawnGround(spots: spots, tiles: spots.map(\.box))
        XCTAssertEqual(try read(ground), [])
        XCTAssertEqual(GroundChoice(drawn: ground, index: try index()).toName().map(\.region.id), ["neighbour"])
    }

    func testAnAntimeridianRegionCoversOnlyItsOwnGround() throws {
        XCTAssertEqual(try read(drawn([[-160, 60, -150, 65]])), ["antimeridian"])
        XCTAssertFalse(try read(drawn([[19.56, 54.27, 22.90, 55.42]])).contains("antimeridian"))
    }

    func testAMapAcrossTheAntimeridianDrawsOnBothSides() throws {
        let ground = drawn([[175, 55, 185, 65]])
        XCTAssertEqual(ground.tiles.count, 2)
        let order = GroundChoice(drawn: ground, index: try index()).toRead()
        XCTAssertEqual(order.map(\.region.id), ["antimeridian"])
        XCTAssertEqual(order[0].share, 1, accuracy: 1e-9)
        // 50 square degrees of each ring lie under the map, of 160 and 1000.
        XCTAssertEqual(order[0].inside, 100.0 / 1160, accuracy: 0.01)
    }

    func testGroundUnderACachedExtractIsNotAskedForAgain() throws {
        let ground = drawn([[33, 44.3, 36.6, 46.2]])
        XCTAssertEqual(try read(ground), ["coastal"])
        try cache("continent")
        XCTAssertEqual(try read(ground).filter { $0 != "continent" }, [])
        let named = GroundChoice(drawn: ground, index: try index()).toName()
        XCTAssertEqual(named.map(\.region.id), ["continent"], "the cached extract holds it all")
    }

    func testAsManyRegionsAreFetchedAsHoldAQuarterOfTheMap() throws {
        // 5 regions, a fifth of the map each: by share, then by name.
        let fifths = drawn([
            [32, 44, 37, 46], [19.5, 54.4, 22.8, 55.3], [27, 56, 32, 58], [40, 44, 45, 46], [62, 53, 67, 55]
        ])
        let all = try index()
        let picks = GroundChoice(drawn: fifths, index: all).toFetch()
        XCTAssertEqual(picks.count, 2, "\(picks.map(\.region.id))")
        XCTAssertGreaterThanOrEqual(picks.map(\.share).reduce(0, +), StyleRecovery.leastShare)
        // With 1 of 5 cached, 1 more passes a quarter.
        try cache("coastal")
        let more = GroundChoice(drawn: fifths, index: all).toFetch()
        XCTAssertEqual(more.count, 1, "\(more.map(\.region.id))")
        XCTAssertNotEqual(more.first?.region.id, "coastal")
        // A map 1 region holds whole needs that region alone.
        FileTools.removeIfPresent(CachedExtracts.destination(for: try XCTUnwrap(all.region("coastal"))))
        XCTAssertEqual(
            GroundChoice(drawn: drawn([[33, 44.3, 36.6, 46.2]]), index: all).toFetch().map(\.region.id),
            ["coastal"]
        )
    }

    /// 3 codes on the coastal region are enough, 2 are not.
    func testARegionIsWorthReadingOnlyForEnoughCodes() throws {
        func report(codes: Int) -> RecoveryReport {
            var left = RecoveryRemainder(codes: 100, never: codes)
            var tallied: [Int: Int] = [:]
            for code in 0..<codes {
                let slot = Evidence.slot(.point, 0x2a00 + code)
                left.seen[slot] = RemainderSighting()
                tallied[slot] = 5
            }
            left.drawn = [SubdivisionTally(box: box([34, 45, 34.2, 45.2]), codes: tallied)]
            var out = RecoveryReport()
            out.remainder = left
            out.drawn = drawn([[33, 44.3, 36.6, 46.2]])
            return out
        }
        let worth = try XCTUnwrap(GroundChoice.worth(after: report(codes: 3), index: try index()))
        XCTAssertEqual(worth.region.id, "coastal")
        XCTAssertEqual(worth.codes, 3)
        XCTAssertNil(GroundChoice.worth(after: report(codes: 2), index: try index()))
        XCTAssertNil(GroundChoice.worth(after: RecoveryReport(), index: try index()), "no remainder, nothing to read")
    }
}
