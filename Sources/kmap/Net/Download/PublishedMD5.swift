import Foundation

/// The MD5 that a server publishes beside a file.
enum PublishedMD5 {
    /// The hash of an `.md5` file, `<hash>  <filename>`, in lowercase. Nil where it is missing or
    /// malformed.
    static func fetch(_ url: URL) async -> String? {
        guard let data = try? await Fetch.briefly(url), let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        guard let token = text.split(whereSeparator: \.isWhitespace).first, token.count == 32,
            token.allSatisfy({ $0.isHexDigit })
        else { return nil }
        return token.lowercased()
    }
}
