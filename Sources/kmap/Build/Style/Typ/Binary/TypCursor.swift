/// A position in the bytes of a compiled TYP. Numbers are little-endian; past the end they are 0.
struct TypCursor {
    let data: [UInt8]
    var position: Int

    init(_ data: [UInt8], at position: Int) {
        self.data = data
        self.position = position
    }

    func has(_ count: Int) -> Bool { position + count <= data.count }

    mutating func u1() -> Int {
        defer { position += 1 }
        return position < data.count ? Int(data[position]) : 0
    }

    mutating func u2() -> Int { un(2) }

    mutating func u4() -> Int { un(4) }

    mutating func un(_ count: Int) -> Int {
        var value = 0
        for i in 0..<count { value |= u1() << (8 * i) }
        return value
    }

    mutating func raw(_ count: Int) throws -> [UInt8] {
        guard count >= 0, has(count) else { throw TypReadError.truncated }
        defer { position += count }
        return Array(data[position..<(position + count)])
    }

    /// Stored as blue, green, red.
    mutating func rgb() throws -> String {
        let bytes = try raw(3)
        return RGB(red: bytes[2], green: bytes[1], blue: bytes[0]).hex
    }

    /// Nil for a transparent slot, which the file does not store.
    mutating func colours(_ transparent: [Bool]) throws -> [String?] {
        try transparent.map { $0 ? nil : try rgb() }
    }

    /// Rows of whole bytes, the low bits first.
    mutating func pixels(width: Int, height: Int, bitsPerPixel: Int) throws -> [[Int]] {
        let mask = (1 << bitsPerPixel) - 1
        return try (0..<height).map { _ in
            let bytes = try raw((width * bitsPerPixel + 7) / 8)
            return (0..<width).map { x in
                let bit = x * bitsPerPixel
                return (Int(bytes[bit / 8]) >> (bit % 8)) & mask
            }
        }
    }

    /// The pattern of a line or polygon, 32 wide. A set bit is the first colour, as in
    /// `ColourInfo.getIndex` of mkgmap.
    mutating func pattern(height: Int) throws -> [[Int]] {
        try pixels(width: 32, height: height, bitsPerPixel: 1).map { row in row.map { 1 - $0 } }
    }

    /// By language. The length before them is 1 byte with `len << 1 | 1`, or 2 with `len << 2`.
    mutating func labels(codePage: Int) throws -> [(language: Int, text: String)] {
        guard position < data.count else { throw TypReadError.truncated }
        let length = data[position] & 1 == 1 ? u1() >> 1 : u2() >> 2
        return Self.labels(in: try raw(length), codePage: codePage)
    }

    /// Each is a byte of the language and the text up to a 0.
    static func labels(in blob: [UInt8], codePage: Int) -> [(language: Int, text: String)] {
        var out: [(language: Int, text: String)] = []
        var i = 0
        while i < blob.count {
            let end = blob[(i + 1)...].firstIndex(of: 0) ?? blob.count
            let text = CodePageDecoder.decodeLenient(Array(blob[(i + 1)..<end]), codePage: codePage)
            out.append((Int(blob[i]), text))
            i = end + 1
        }
        return out
    }
}
