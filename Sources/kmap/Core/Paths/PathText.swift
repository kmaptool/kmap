import Foundation

/// Paths as typed and displayed.
enum PathText {
    /// With `~` for the home folder.
    static func display(_ url: URL) -> String {
        let path = url.path
        let home = Paths.home.path
        // With the separator, as /home/al is not a parent of /home/alex.
        let inside = home.hasSuffix("/") ? home : home + "/"
        guard path == home || path.hasPrefix(inside) else { return path }
        return "~" + path.dropFirst(inside.count - 1)
    }

    /// Whether the path is independent of the current folder: from the root, a drive with its root,
    /// a share, or `~`. `D:foo` on Windows is relative.
    static func isFull(_ typed: String) -> Bool {
        let path = unquoted(typed)
        if path.hasPrefix("~") { return true }
        #if os(Windows)
        let scalars = Array(path.unicodeScalars)
        if scalars.count >= 3, scalars[0].properties.isAlphabetic, scalars[1] == ":",
            scalars[2] == "\\" || scalars[2] == "/"
        {
            return true
        }
        return path.hasPrefix("\\\\") || path.hasPrefix("//")
        #else
        return path.hasPrefix("/")
        #endif
    }

    /// With the home folder in place of a leading `~`.
    static func expand(_ typed: String) -> URL {
        let path = unquoted(typed)
        return URL(fileURLWithPath: path.hasPrefix("~") ? NSString(string: path).expandingTildeInPath : path)
    }

    /// Without the spaces at the ends and the quotes of Windows Explorer.
    private static func unquoted(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2,
            (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'"))
        else { return trimmed }
        return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }
}
