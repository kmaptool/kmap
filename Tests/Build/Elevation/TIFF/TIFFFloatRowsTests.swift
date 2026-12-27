import XCTest

@testable import kmap

final class TIFFFloatRowsTests: XCTestCase {
    /// Around whole numbers of vectors.
    private let widths = [1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 100, 512, 3601]

    func testVectorsUndoTheHorizontalPredictorAsThePlainLoopDoes() {
        var random = SplitMix64(state: 20_261_005)
        for width in widths {
            let rows = 3
            let raw = (0..<(width * 4 * rows)).map { _ in UInt8.random(in: 0...255, using: &random) }
            for differenced in [true, false] {
                var plainBytes = raw
                var plain = [Float](repeating: 0, count: width * rows)
                plainBytes.withUnsafeMutableBufferPointer { bytes in
                    plain.withUnsafeMutableBufferPointer {
                        TIFFFloatRows.plainWords(
                            bytes.baseAddress!,
                            width: width,
                            rows: rows,
                            bigEndian: false,
                            differenced: differenced,
                            into: $0.baseAddress!
                        )
                    }
                }
                VectorTiers.each { tier in
                    var bytes = raw
                    var vector = [Float](repeating: 0, count: width * rows)
                    bytes.withUnsafeMutableBufferPointer { bytes in
                        vector.withUnsafeMutableBufferPointer {
                            TIFFFloatRows.words(
                                bytes.baseAddress!,
                                width: width,
                                rows: rows,
                                bigEndian: false,
                                differenced: differenced,
                                into: $0.baseAddress!
                            )
                        }
                    }
                    XCTAssertEqual(vector.map(\.bitPattern), plain.map(\.bitPattern), "width \(width), tier \(tier)")
                    XCTAssertEqual(bytes, raw, "the input is left as it was")
                }
            }
        }
    }

    func testVectorsUndoTheFloatingPointPredictorAsThePlainLoopDoes() {
        var random = SplitMix64(state: 20_261_006)
        for width in widths {
            let rows = 3
            let raw = (0..<(width * 4 * rows)).map { _ in UInt8.random(in: 0...255, using: &random) }
            var plainBytes = raw
            var plain = [Float](repeating: 0, count: width * rows)
            plainBytes.withUnsafeMutableBufferPointer { bytes in
                plain.withUnsafeMutableBufferPointer {
                    TIFFFloatRows.plainPlanes(bytes.baseAddress!, width: width, rows: rows, into: $0.baseAddress!)
                }
            }
            VectorTiers.each { tier in
                var vectorBytes = raw
                var vector = [Float](repeating: 0, count: width * rows)
                let done = vectorBytes.withUnsafeMutableBufferPointer { bytes in
                    vector.withUnsafeMutableBufferPointer {
                        TIFFFloatRows.vectorPlanes(bytes.baseAddress!, width: width, rows: rows, into: $0.baseAddress!)
                    }
                }
                XCTAssertEqual(done, tier > 0, "tier \(tier): only the lowest does nothing")
                guard done else { return }
                XCTAssertEqual(vector.map(\.bitPattern), plain.map(\.bitPattern), "width \(width), tier \(tier)")
                XCTAssertEqual(vectorBytes, plainBytes, "width \(width), tier \(tier): the sums left in place")
            }
        }
    }
}
