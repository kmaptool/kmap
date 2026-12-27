import CVector

/// Rows of 32-bit floats out of a tile's bytes.
enum TIFFFloatRows {
    /// Under the horizontal predictor each row is summed first, as integers, the way libtiff does.
    static func words(
        _ raw: UnsafeMutablePointer<UInt8>,
        width: Int,
        rows: Int,
        bigEndian: Bool,
        differenced: Bool,
        into floats: UnsafeMutablePointer<Float>
    ) {
        if !bigEndian, kmap_word_rows(raw, width, rows, differenced ? 1 : 0, floats) != 0 { return }
        plainWords(raw, width: width, rows: rows, bigEndian: bigEndian, differenced: differenced, into: floats)
    }

    /// A word at a time: for big-endian files, and where there is no vector code.
    static func plainWords(
        _ raw: UnsafeMutablePointer<UInt8>,
        width: Int,
        rows: Int,
        bigEndian: Bool,
        differenced: Bool,
        into floats: UnsafeMutablePointer<Float>
    ) {
        let words = UnsafeRawPointer(raw)
        for r in 0..<rows {
            let line = floats + r * width
            var previous: UInt32 = 0
            for k in 0..<width {
                let word = words.loadUnaligned(fromByteOffset: (r * width + k) * 4, as: UInt32.self)
                var value = bigEndian ? UInt32(bigEndian: word) : UInt32(littleEndian: word)
                if differenced {
                    value &+= previous
                    previous = value
                }
                line[k] = Float(bitPattern: value)
            }
        }
    }

    /// Under the floating-point predictor: a row is 4 planes of bytes, most significant first,
    /// differenced as 1 run. The bytes are undone in place.
    static func planes(
        _ raw: UnsafeMutablePointer<UInt8>,
        width: Int,
        rows: Int,
        into floats: UnsafeMutablePointer<Float>
    ) {
        if !vectorPlanes(raw, width: width, rows: rows, into: floats) {
            plainPlanes(raw, width: width, rows: rows, into: floats)
        }
    }

    /// False, with nothing done, where there is no vector code.
    static func vectorPlanes(
        _ raw: UnsafeMutablePointer<UInt8>,
        width: Int,
        rows: Int,
        into floats: UnsafeMutablePointer<Float>
    ) -> Bool {
        kmap_float_rows(raw, width, rows, floats) != 0
    }

    /// A byte at a time.
    static func plainPlanes(
        _ raw: UnsafeMutablePointer<UInt8>,
        width: Int,
        rows: Int,
        into floats: UnsafeMutablePointer<Float>
    ) {
        let stride = width * 4
        guard stride > 0 else { return }
        for r in 0..<rows {
            let row = raw + r * stride
            var sum = row[0]
            for i in 1..<stride {
                sum &+= row[i]
                row[i] = sum
            }
            let p0 = row, p1 = row + width, p2 = row + 2 * width, p3 = row + 3 * width
            let line = floats + r * width
            for s in 0..<width {
                let bits = UInt32(p0[s]) << 24 | UInt32(p1[s]) << 16 | UInt32(p2[s]) << 8 | UInt32(p3[s])
                line[s] = Float(bitPattern: bits)
            }
        }
    }
}
