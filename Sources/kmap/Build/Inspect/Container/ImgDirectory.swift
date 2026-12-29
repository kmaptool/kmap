import Foundation

/// Entries of 512 bytes from the sector in byte 0x40. The size of a block is `1 << (byte[0x61] +
/// byte[0x62])`.
struct ImgDirectory {
    private static let entrySize = 512
    private static let headBytes = 0x600
    private static let sectorOffset = 0x40
    private static let blockExponents = (0x61, 0x62)
    private static let mostBlock = 1 << 20
    /// The end that a damaged entry states may be far past this.
    private static let mostBytes = 64 << 20

    let files: [ImgSubFile]
    /// From the entry of the directory itself, the first one. Nil without it.
    let end: Int?

    /// Nil where the file is no `.img`.
    init?(of url: URL) {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = (try? handle.read(upToCount: Self.headBytes)).map([UInt8].init), head.count == Self.headBytes,
            ImgHead.hasSignature(head)
        else { return nil }
        let blockSize = 1 << (Int(head[Self.blockExponents.0]) + Int(head[Self.blockExponents.1]))
        guard blockSize > 0, blockSize <= Self.mostBlock else { return nil }
        let sector = head[Self.sectorOffset] == 0 ? 2 : Int(head[Self.sectorOffset])
        guard (try? handle.seek(toOffset: UInt64(sector * Self.entrySize))) != nil else { return nil }

        let own = Self.entry(from: handle)
        let end = own.flatMap { $0.first == 1 ? Self.blocks(in: $0).max() : nil }.map { ($0 + 1) * blockSize }
        files = Self.files(from: handle, until: end, blockSize: blockSize)
        self.end = end
    }

    private static func files(from handle: FileHandle, until end: Int?, blockSize: Int) -> [ImgSubFile] {
        var order: [String] = []
        var found: [String: ImgSubFile] = [:]
        let start = Int((try? handle.offset()) ?? 0)
        while true {
            let position = Int((try? handle.offset()) ?? 0)
            if let end, position >= end { break }
            guard position - start < mostBytes, let entry = entry(from: handle) else { break }
            // A free slot, which mkgmap skips too. It ends a directory without a known end.
            guard entry.first == 1 else {
                if end != nil { continue }
                break
            }
            // Not the Latin-1 of Foundation: on Linux and Windows it is nil for a large buffer.
            let name = CodePageDecoder.latin1(entry[1..<9]).trimmingCharacters(in: .whitespaces)
            let ext = CodePageDecoder.latin1(entry[9..<12]).trimmingCharacters(in: .whitespaces)
            let key = "\(name).\(ext)"
            // A large file has several entries, the size in the first one.
            if found[key] != nil {
                found[key]?.blocks.append(contentsOf: blocks(in: entry))
                continue
            }
            let size = Int(entry[0x0C]) | Int(entry[0x0D]) << 8 | Int(entry[0x0E]) << 16 | Int(entry[0x0F]) << 24
            found[key] = ImgSubFile(name: name, ext: ext, size: size, blocks: blocks(in: entry), blockSize: blockSize)
            order.append(key)
        }
        return order.compactMap { found[$0] }.filter { !$0.name.isEmpty }
    }

    private static func entry(from handle: FileHandle) -> [UInt8]? {
        guard let raw = try? handle.read(upToCount: entrySize), raw.count == entrySize else { return nil }
        return [UInt8](raw)
    }

    /// 16-bit numbers from 0x20. 0xFFFF is none.
    private static func blocks(in entry: [UInt8]) -> [Int] {
        var blocks: [Int] = []
        blocks.reserveCapacity((entrySize - 0x20) / 2)
        for at in stride(from: 0x20, to: entrySize, by: 2) {
            let block = Int(entry[at]) | Int(entry[at + 1]) << 8
            if block != 0xFFFF { blocks.append(block) }
        }
        return blocks
    }
}
