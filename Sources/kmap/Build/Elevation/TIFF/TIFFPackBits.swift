import Foundation

enum TIFFPackBits {
    /// The count byte to be skipped.
    private static let noOp = -128

    /// A count byte, then that many literals or 1 byte repeated.
    static func decode(_ input: Data, expecting wanted: Int) -> [UInt8] {
        var out = [UInt8]()
        out.reserveCapacity(wanted)
        var at = input.startIndex
        while at < input.endIndex, out.count < wanted {
            let n = Int(Int8(bitPattern: input[at]))
            at += 1
            if n >= 0 {
                let take = min(n + 1, input.endIndex - at)
                out.append(contentsOf: input[at..<(at + take)])
                at += take
            } else if n != noOp {
                guard at < input.endIndex else { break }
                out.append(contentsOf: [UInt8](repeating: input[at], count: -n + 1))
                at += 1
            }
        }
        return out
    }
}
