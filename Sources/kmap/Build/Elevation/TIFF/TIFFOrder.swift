import Foundation

/// The byte order of a file.
struct TIFFOrder {
    let bigEndian: Bool

    init(bigEndian: Bool) {
        self.bigEndian = bigEndian
    }

    /// From the mark a file opens with, II or MM.
    init?(opening data: Data) {
        switch data.prefix(2).map({ $0 }) {
        case [0x49, 0x49]: bigEndian = false
        case [0x4D, 0x4D]: bigEndian = true
        default: return nil
        }
    }

    /// `width` bytes at `at`, counted from the start of `data`; 0 past its end.
    func word(_ data: Data, _ at: Int, _ width: Int) -> UInt64 {
        data.withUnsafeBytes { raw in
            guard at >= 0, at + width <= raw.count else { return 0 }
            var value: UInt64 = 0
            for i in 0..<width {
                value = value << 8 | UInt64(raw[at + (bigEndian ? i : width - 1 - i)])
            }
            return value
        }
    }

    func int(_ data: Data, _ at: Int, _ width: Int) -> Int {
        Int(truncatingIfNeeded: word(data, at, width))
    }

    /// Nil for the types not read: text, rationals and signed integers.
    func number(_ data: Data, _ at: Int, type: TIFFFieldType) -> Double? {
        switch type {
        case .byte, .short, .long, .long8: Double(word(data, at, type.size))
        case .float: Double(Float(bitPattern: UInt32(truncatingIfNeeded: word(data, at, type.size))))
        case .double: Double(bitPattern: word(data, at, type.size))
        default: nil
        }
    }
}
