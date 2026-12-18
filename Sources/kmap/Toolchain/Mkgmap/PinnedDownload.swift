import Foundation

/// The jar is run and the source compiled, so any other file is refused.
struct PinnedDownload: Sendable {
    let url: URL
    let sha256: String

    var file: String { url.lastPathComponent }

    func verify(_ downloaded: URL) throws {
        let digest = SHA256.hex(ofFileAt: downloaded) ?? "unreadable"
        guard digest == sha256 else {
            throw InstallError(t("%@ does not match the expected checksum (SHA-256 %@) — rejected", file, digest))
        }
    }
}
