import Foundation

/// For files published with an `.md5` beside them.
typealias MD5 = StreamingDigest<MD5Rounds>
/// For archives with a published checksum.
typealias SHA256 = StreamingDigest<SHA256Rounds>

/// A hash of bytes given in parts, to check a download. CryptoKit is only on Apple platforms.
struct StreamingDigest<Rounds: DigestRounds> {
    private var rounds = Rounds()
    private var length: UInt64 = 0
    /// Less than a block.
    private var tail = [UInt8]()

    init() {
        tail.reserveCapacity(Self.blockSize)
    }

    private static var blockSize: Int { 64 }

    static func hex(_ digest: [UInt8]) -> String {
        let alphabet = Array("0123456789abcdef".utf8)
        return String(decoding: digest.flatMap { [alphabet[Int($0 >> 4)], alphabet[Int($0 & 0x0F)]] }, as: UTF8.self)
    }

    static func hex(of bytes: [UInt8]) -> String {
        var digest = Self()
        digest.update(bytes)
        return digest.finalizeHex()
    }

    static func hex(of data: Data) -> String {
        var digest = Self()
        digest.update(data)
        return digest.finalizeHex()
    }

    /// Read in chunks, as an archive may be large. Nil where the file cannot be read.
    static func hex(ofFileAt url: URL, chunk: Int = 1 << 20) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var digest = Self()
        do {
            while try Pool.drained({
                guard let data = try handle.read(upToCount: chunk), !data.isEmpty else { return false }
                digest.update(data)
                return true
            }) {}
        } catch {
            return nil
        }
        return digest.finalizeHex()
    }

    mutating func update(_ data: Data) {
        data.withUnsafeBytes { update($0) }
    }

    mutating func update(_ bytes: [UInt8]) {
        bytes.withUnsafeBytes { update($0) }
    }

    mutating func update(_ bytes: UnsafeRawBufferPointer) {
        length &+= UInt64(bytes.count)
        absorb(bytes)
    }

    /// The hash must not be used after.
    mutating func finalize() -> [UInt8] {
        // A 1 bit, zeros to 8 bytes before the end of a block, then the length.
        let used = tail.count + 1 + 8
        let zeros = (Self.blockSize - used % Self.blockSize) % Self.blockSize
        let padding = [0x80] + [UInt8](repeating: 0, count: zeros) + Rounds.bytes(ofLength: length &* 8)
        padding.withUnsafeBytes { absorb($0) }
        return rounds.digest
    }

    /// In lower case, as checksums are published.
    mutating func finalizeHex() -> String { Self.hex(finalize()) }

    private mutating func absorb(_ bytes: UnsafeRawBufferPointer) {
        guard let base = bytes.baseAddress, !bytes.isEmpty else { return }
        var offset = 0
        if !tail.isEmpty {
            offset = min(Self.blockSize - tail.count, bytes.count)
            tail.append(contentsOf: UnsafeRawBufferPointer(rebasing: bytes[..<offset]))
            guard tail.count == Self.blockSize else { return }
            tail.withUnsafeBytes { block in
                if let start = block.baseAddress { rounds.absorb(start) }
            }
            tail.removeAll(keepingCapacity: true)
        }
        // Whole blocks are read without a copy.
        while offset + Self.blockSize <= bytes.count {
            rounds.absorb(base + offset)
            offset += Self.blockSize
        }
        if offset < bytes.count { tail.append(contentsOf: UnsafeRawBufferPointer(rebasing: bytes[offset...])) }
    }
}
