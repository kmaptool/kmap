import Foundation

/// Distinguishes TYPs by their bytes. 0 is a file that could not be read.
enum TypFingerprint {
    /// Of the TYP alone where it is in a `.img`.
    static func of(_ url: URL) -> UInt64 { bytes(of: url).map { FNV1a.hash($0) } ?? 0 }

    private static func bytes(of url: URL) -> Data? {
        guard ImgContainer.isImg(url) else { return try? Data(contentsOf: url) }
        return ImgTyp.file(in: url).flatMap { ImgContainer.read($0, from: url) }
    }
}
