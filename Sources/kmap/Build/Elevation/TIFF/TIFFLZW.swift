import Foundation

enum TIFFLZW {
    private static let clear = 256, end = 257, firstFree = 258, firstWidth = 9, widestCode = 12

    /// Codes run most significant bit first, 9 bits wide at first, and widen 1 code early, at 511
    /// and not 512. Stops at `wanted` bytes or soon after, where the codes end, and at a code that
    /// cannot be.
    static func decode(_ input: Data, expecting wanted: Int) -> [UInt8] {
        var out = [UInt8]()
        out.reserveCapacity(wanted)
        // A text is the one before it and a byte more: a place in `out`, as it was written there.
        var starts = [Int](repeating: 0, count: 1 << widestCode), lengths = starts
        var free = firstFree, width = firstWidth
        var previous: Range<Int>?
        input.withUnsafeBytes { input in
            var at = 0, bits: UInt32 = 0, held = 0
            while out.count < wanted {
                while held < width, at < input.count {
                    bits = bits << 8 | UInt32(input[at])
                    at += 1
                    held += 8
                }
                guard held >= width else { return }
                held -= width
                let code = Int(bits >> UInt32(held)) & (1 << width - 1)
                if code == end { return }
                if code == clear {
                    (free, width, previous) = (firstFree, firstWidth, nil)
                    continue
                }
                // The text of the code that this one completes: the last one and its next byte.
                if let previous, free < starts.count {
                    starts[free] = previous.lowerBound
                    lengths[free] = previous.count + 1
                    free += 1
                }
                let start = out.count
                if code < clear {
                    out.append(UInt8(code))
                } else {
                    guard code < free else { return }
                    // Byte by byte, as it may run into itself.
                    for from in starts[code]..<starts[code] + lengths[code] { out.append(out[from]) }
                }
                previous = start..<out.count
                if free + 1 >= 1 << width, width < widestCode { width += 1 }
            }
        }
        return out
    }
}
