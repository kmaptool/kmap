import Foundation

/// An `.img`: a file system like FAT, with the files of a map.
enum ImgContainer {
    /// The files with a header of their own, `GARMIN` at byte 2.
    private static let headed: Set<String> = ["TRE", "RGN", "LBL", "NET", "NOD", "DEM", "MDR", "SRT", "TYP"]

    static func isImg(_ url: URL) -> Bool { ImgHead.read(0x200, of: url).map(ImgHead.hasSignature) ?? false }

    static func directory(of url: URL) -> [ImgSubFile] { ImgDirectory(of: url)?.files ?? [] }

    /// Whether every listed block is in the file. With `headers`, also whether the subfiles have their
    /// headers and the directory its own entry, written last: mkgmap does not report a full disk. A
    /// locked map has no readable headers.
    static func isWhole(_ url: URL, headers: Bool = true) -> Bool {
        guard let directory = ImgDirectory(of: url), !directory.files.isEmpty, !headers || directory.end != nil
        else { return false }
        let length = Int(FileTools.size(of: url))
        guard directory.end.map({ $0 <= length }) ?? true, let handle = try? FileHandle(forReadingFrom: url)
        else { return false }
        defer { try? handle.close() }
        return directory.files.allSatisfy { fits($0, in: length) && (!headers || hasHeader($0, in: handle)) }
    }

    /// Nil where not all of it is there: a part would pass for a smaller map.
    static func read(_ file: ImgSubFile, from url: URL, offset: Int = 0, length: Int? = nil) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var remaining = min(length ?? (file.size - offset), max(0, file.size - offset))
        var cursor = offset
        var out = Data()
        // By the blocks too: a damaged directory may state 4 GB.
        out.reserveCapacity(max(0, min(remaining, file.blocks.count * file.blockSize)))
        while remaining > 0 {
            let block = cursor / file.blockSize, within = cursor % file.blockSize
            guard block < file.blocks.count else { break }
            let take = min(file.blockSize - within, remaining)
            guard (try? handle.seek(toOffset: UInt64(file.blocks[block] * file.blockSize + within))) != nil,
                let count = Pool.drained({
                    let chunk = try? handle.read(upToCount: take)
                    out.append(chunk ?? Data())
                    return chunk?.count
                }), count > 0
            else { break }
            cursor += count
            remaining -= count
        }
        return out.isEmpty || remaining > 0 ? nil : out
    }

    private static func fits(_ file: ImgSubFile, in length: Int) -> Bool {
        let used = (file.size + file.blockSize - 1) / file.blockSize
        guard used <= file.blocks.count else { return false }
        return file.blocks.prefix(used).enumerated().allSatisfy { index, block in
            let tail = index == used - 1 ? (file.size - 1) % file.blockSize + 1 : file.blockSize
            return block * file.blockSize + tail <= length
        }
    }

    /// True for a file of another kind too.
    private static func hasHeader(_ file: ImgSubFile, in handle: FileHandle) -> Bool {
        guard file.size >= 9, headed.contains(file.ext.uppercased()), let first = file.blocks.first else { return true }
        guard (try? handle.seek(toOffset: UInt64(first * file.blockSize))) != nil,
            let head = try? handle.read(upToCount: 9), head.count == 9
        else { return false }
        return head.dropFirst(2).elementsEqual("GARMIN ".utf8)
    }
}
