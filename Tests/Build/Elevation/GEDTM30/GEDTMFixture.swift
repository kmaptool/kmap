import Foundation

@testable import kmap

/// A small BigTIFF of the real layout, its pixel (0, 0) centred on 10E, 45N + 2 arc seconds.
enum GEDTMFixture {
    static let nodata: Float = 3.4e38
    private static let width = 6, height = 6, tile = 4

    static func file(sea: Bool = false) -> Data {
        var tiles: [[UInt8]] = []
        for tileRow in 0..<2 {
            for tileColumn in 0..<2 {
                var raw: [UInt8] = []
                for r in 0..<tile {
                    var previous: UInt32 = 0
                    for c in 0..<tile {
                        let row = tileRow * tile + r, column = tileColumn * tile + c
                        let v = sea ? nodata : (row < height && column < width ? value(row, column) : 0)
                        let word = v.bitPattern
                        raw += le(UInt64(word &- previous), 4)
                        previous = word
                    }
                }
                tiles.append(Deflate.deflate(raw)!)
            }
        }
        var body: [UInt8] = []
        var offsets: [UInt64] = []
        for t in tiles {
            offsets.append(UInt64(16 + body.count))
            body += t
        }
        func place(_ bytes: [UInt8]) -> UInt64 {
            let at = UInt64(16 + body.count)
            body += bytes
            return at
        }
        let offsetsAt = place(offsets.flatMap { le($0, 8) })
        let countsAt = place(tiles.flatMap { le(UInt64($0.count), 4) })
        let step = 1.0 / 3600
        let scaleAt = place([step, step, 0].flatMap { le($0.bitPattern, 8) })
        let tie = [0, 0, 0, 10 - step / 2, 45 + 2 * step + step / 2, 0]
        let tieAt = place(tie.flatMap { le($0.bitPattern, 8) })
        // (tag, type, count, value or offset)
        let nodataText = UInt64(littleEndianBytes: Array("3.4e38".utf8) + [0, 0])
        var entries: [(Int, Int, Int, UInt64)] = []
        entries.append((256, 3, 1, UInt64(width)))
        entries.append((257, 3, 1, UInt64(height)))
        entries.append((258, 3, 1, 32))
        entries.append((259, 3, 1, 8))
        entries.append((277, 3, 1, 1))
        entries.append((317, 3, 1, 2))
        entries.append((322, 3, 1, UInt64(tile)))
        entries.append((323, 3, 1, UInt64(tile)))
        entries.append((324, 16, 4, offsetsAt))
        entries.append((325, 4, 4, countsAt))
        entries.append((339, 3, 1, 3))
        entries.append((33550, 12, 3, scaleAt))
        entries.append((33922, 12, 6, tieAt))
        entries.append((42113, 2, 7, nodataText))
        let ifd = UInt64(16 + body.count)
        var out: [UInt8] = [0x49, 0x49]
        out += le(43, 2)
        out += le(8, 2)
        out += le(0, 2)
        out += le(ifd, 8)
        out += body
        out += le(UInt64(entries.count), 8)
        for (tag, type, count, field) in entries {
            out += le(UInt64(tag), 2)
            out += le(UInt64(type), 2)
            out += le(UInt64(count), 8)
            out += le(field, 8)
        }
        out += le(0, 8)
        return Data(out)
    }

    private static func le(_ value: UInt64, _ width: Int) -> [UInt8] {
        (0..<width).map { UInt8(truncatingIfNeeded: value >> (8 * UInt64($0))) }
    }

    /// Pixel (row, column) holds row * 10 + column + 0.5, except a negative one and a hole.
    private static func value(_ row: Int, _ column: Int) -> Float {
        if row == 3 && column == 1 { return nodata }
        if row == 2 && column == 2 { return -2.5 }
        return Float(row * 10 + column) + 0.5
    }
}

private extension UInt64 {
    init(littleEndianBytes bytes: [UInt8]) {
        self = bytes.prefix(8).enumerated().reduce(0) { $0 | UInt64($1.element) << (8 * UInt64($1.offset)) }
    }
}
