import XCTest

@testable import kmap

final class HGTHeightsTests: XCTestCase {
    private let lengths = [0, 1, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 100, 3601]

    /// Heights a rounding or a mask can get wrong, and random ones around them.
    private func heights(_ count: Int, random: inout SplitMix64) -> [Double] {
        let awkward: [Double] = [
            0.5, -0.5, 1.5, -2.5, 0.49999999999999994, -0.49999999999999994, 2.4999, -2.5001,
            32767.4, 32767.5, 40000, -32768.5, -40000, .nan, .infinity, -.infinity, 0, -0.0, 3.4e38,
            Double(Float(0.5).nextDown), Double.leastNormalMagnitude / 2, -Double.leastNormalMagnitude / 2, 3e9, -3e9,
            1e300
        ]
        return (0..<count).map { i in
            i % 3 == 0 ? awkward[(i / 3) % awkward.count] : Double.random(in: -500...9000, using: &random)
        }
    }

    func testVectorsStoreDoublesAsThePlainLoopDoes() {
        var random = SplitMix64(state: 20_261_003)
        for count in lengths {
            let input = heights(count, random: &random)
            var plain = [UInt8](repeating: 0xEE, count: count * 2)
            let plainStored = plain.withUnsafeMutableBufferPointer { out in
                HGTHeights.plainStore(count: count, into: out.baseAddress!) { input[$0] }
            }
            VectorTiers.each { tier in
                var vector = [UInt8](repeating: 0xEE, count: count * 2)
                let stored = input.withUnsafeBufferPointer { heights in
                    vector.withUnsafeMutableBufferPointer { out in
                        HGTHeights.store(heights.baseAddress!, count: count, into: out.baseAddress!)
                    }
                }
                XCTAssertEqual(stored, plainStored, "count \(count), tier \(tier)")
                XCTAssertEqual(vector, plain, "count \(count), tier \(tier)")
            }
        }
    }

    func testVectorsStoreFloatsAsThePlainLoopDoes() {
        var random = SplitMix64(state: 20_261_004)
        for count in lengths {
            for nodata in [Float.greatestFiniteMagnitude, .nan, 0, -0.0, -32768, nil] as [Float?] {
                // Holes every 5th place, so each lane of every vector meets one.
                var input = heights(count, random: &random).map(Float.init)
                if let nodata { for i in stride(from: 2, to: count, by: 5) { input[i] = nodata } }
                var plain = [UInt8](repeating: 0xEE, count: count * 2)
                let plainStored = plain.withUnsafeMutableBufferPointer { out in
                    HGTHeights.plainStore(count: count, into: out.baseAddress!) { i in
                        input[i] == nodata ? nil : Double(input[i])
                    }
                }
                VectorTiers.each { tier in
                    var vector = [UInt8](repeating: 0xEE, count: count * 2)
                    let stored = input.withUnsafeBufferPointer { heights in
                        vector.withUnsafeMutableBufferPointer { out in
                            HGTHeights.store(
                                heights.baseAddress!,
                                count: count,
                                nodata: nodata,
                                into: out.baseAddress!
                            )
                        }
                    }
                    XCTAssertEqual(
                        stored,
                        plainStored,
                        "count \(count), tier \(tier), nodata \(String(describing: nodata))"
                    )
                    XCTAssertEqual(vector, plain, "count \(count), tier \(tier), nodata \(String(describing: nodata))")
                }
            }
        }
    }
}
