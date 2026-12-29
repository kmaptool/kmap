/// What differs between hashes: the state, the compression of a block of 64 bytes, and the byte
/// order.
protocol DigestRounds {
    var digest: [UInt8] { get }

    init()

    /// The length of the message as the last 8 bytes of the padding.
    static func bytes(ofLength bits: UInt64) -> [UInt8]

    mutating func absorb(_ block: UnsafeRawPointer)
}
