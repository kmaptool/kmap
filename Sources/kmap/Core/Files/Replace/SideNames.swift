import Foundation

/// The names beside a file while it is replaced. No person uses these endings, unlike `.old`.
enum SideNames {
    private static let asideEnding = ".kmap-old", copyEnding = ".kmap-new"
    private static let markLength = 8

    static func aside(_ url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + asideEnding)
    }

    /// Nil for any other name.
    static func original(ofAside name: String) -> String? {
        name.hasSuffix(asideEnding) ? String(name.dropLast(asideEnding.count)) : nil
    }

    /// Where a copy from another volume is made, to be renamed to `destination`.
    static func copy(of destination: URL) -> URL {
        destination.appendingPathExtension(UUID().uuidString.prefix(markLength) + copyEnding)
    }

    static func isCopy(_ name: String) -> Bool {
        guard name.hasSuffix(copyEnding) else { return false }
        let marked = name.dropLast(copyEnding.count), mark = marked.suffix(markLength)
        return mark.count == markLength && mark.allSatisfy(\.isHexDigit) && marked.dropLast(markLength).last == "."
    }
}
