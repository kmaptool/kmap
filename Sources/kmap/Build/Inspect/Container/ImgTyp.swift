import Foundation

/// The TYP in an `.img`.
enum ImgTyp {
    /// A TYP has a few megabytes at most.
    private static let mostBytes = 64 << 20
    private static let headerBytes = 0x33

    /// `files` are those of the `.img`, where its directory is read already.
    static func file(in url: URL, files: [ImgSubFile]? = nil) -> ImgSubFile? {
        (files ?? ImgContainer.directory(of: url)).first { $0.ext.uppercased() == "TYP" }
    }

    /// Nil also for a TYP without a family id.
    static func identity(
        in url: URL,
        files: [ImgSubFile]? = nil
    ) -> (familyID: Int, productID: Int, size: Int)? {
        header(in: url, files: files).flatMap { $0.familyID > 0 ? $0 : nil }
    }

    /// `GARMIN TYP` at offset 2, family id at 0x2F, product id at 0x31, both 16-bit little-endian.
    /// A family id of 0 is none.
    static func header(
        in url: URL,
        files: [ImgSubFile]? = nil
    ) -> (familyID: Int, productID: Int, size: Int)? {
        guard let file = file(in: url, files: files),
            let head = ImgContainer.read(file, from: url, length: headerBytes),
            head.count == headerBytes, head.dropFirst(2).starts(with: "GARMIN TYP".utf8)
        else { return nil }
        let bytes = [UInt8](head)
        let family = Int(bytes[0x2F]) | Int(bytes[0x30]) << 8
        let product = Int(bytes[0x31]) | Int(bytes[0x32]) << 8
        return (family, max(1, product), file.size)
    }

    /// Nil where the map has no TYP. Throws where the TYP cannot be read.
    static func decoded(in url: URL) throws -> TypBinary? {
        guard let file = file(in: url) else { return nil }
        guard file.size <= mostBytes else { throw TypReadError.notATyp }
        guard let data = ImgContainer.read(file, from: url) else { throw TypReadError.truncated }
        return try TypBinaryReader.decode([UInt8](data))
    }

    static func extract(from url: URL, to destination: URL) throws {
        guard let file = file(in: url), let data = ImgContainer.read(file, from: url), data.count > headerBytes else {
            throw TypReadError.truncated
        }
        Folders.ensure(destination.deletingLastPathComponent())
        try FileTools.write(data, to: destination)
    }
}
