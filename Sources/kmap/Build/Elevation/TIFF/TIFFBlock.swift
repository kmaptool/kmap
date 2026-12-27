/// A tile or strip: its size and how its bytes hold the samples.
struct TIFFBlock: Sendable {
    let width: Int
    let height: Int
    let sample: TIFFSample
    let predictor: TIFFPredictor
    let bigEndian: Bool
    /// Of a sample without a height.
    var nodata: Float?

    var samples: Int { width * height }
    var bytes: Int { samples * sample.size }

    /// Of a tile that is not in the file: 0 where the raster has no mark for nodata.
    var missing: [Float] { [Float](repeating: nodata == nil ? 0 : .nan, count: samples) }

    /// - Parameter raw: `bytes` decompressed bytes. The floating-point predictor is undone in
    ///   place.
    /// - Returns: the samples, not a number where there is no height.
    func heights(from raw: inout [UInt8]) -> [Float] {
        var samples = floats(from: &raw)
        guard let nodata else { return samples }
        for at in samples.indices where samples[at] == nodata { samples[at] = .nan }
        return samples
    }

    /// - Parameter raw: as for `heights`.
    func floats(from raw: inout [UInt8]) -> [Float] {
        switch sample {
        case .uint16: integers(raw, as: UInt16.self) { Float($0) }
        case .int16: integers(raw, as: UInt16.self) { Float(Int16(bitPattern: $0)) }
        case .uint32: integers(raw, as: UInt32.self) { Float($0) }
        case .int32: integers(raw, as: UInt32.self) { Float(Int32(bitPattern: $0)) }
        case .float32: float32(&raw)
        }
    }

    private func float32(_ raw: inout [UInt8]) -> [Float] {
        [Float](unsafeUninitializedCapacity: samples) { out, filled in
            filled = samples
            raw.withUnsafeMutableBufferPointer { raw in
                guard let start = raw.baseAddress, let floats = out.baseAddress else { return }
                if predictor == .floatingPoint {
                    TIFFFloatRows.planes(start, width: width, rows: height, into: floats)
                } else {
                    TIFFFloatRows.words(
                        start,
                        width: width,
                        rows: height,
                        bigEndian: bigEndian,
                        differenced: predictor == .horizontal,
                        into: floats
                    )
                }
            }
        }
    }

    @inline(__always)
    private func integers<Word: FixedWidthInteger>(
        _ raw: [UInt8],
        as: Word.Type,
        number: (Word) -> Float
    ) -> [Float] {
        let differenced = predictor == .horizontal
        return [Float](unsafeUninitializedCapacity: samples) { out, filled in
            filled = samples
            raw.withUnsafeBytes { bytes in
                for row in 0..<height {
                    var previous: Word = 0
                    for at in (row * width)..<((row + 1) * width) {
                        let word = bytes.loadUnaligned(fromByteOffset: at * MemoryLayout<Word>.size, as: Word.self)
                        var value = bigEndian ? Word(bigEndian: word) : Word(littleEndian: word)
                        if differenced {
                            value &+= previous
                            previous = value
                        }
                        out[at] = number(value)
                    }
                }
            }
        }
    }
}
