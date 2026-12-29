import Foundation

/// The command that shows a file in the file manager of the desktop.
enum FileReveal {
    /// Kept, as it searches `PATH` and is read at every redraw.
    static let isAvailable = command(for: URL(fileURLWithPath: "/")) != nil

    /// Selects the file. On Linux it opens the folder, as `xdg-open` cannot select.
    /// - Returns: nil without a file manager.
    static func command(
        for url: URL,
        on platform: Platform = Platform.current,
        which: (String) -> String? = { ProgramSearch.which($0) }
    ) -> (executable: String, arguments: [String])? {
        switch platform {
        case .macOS:
            return which("open").map { ($0, ["-R", url.path]) }
        case .wsl:
            guard let explorer = which("explorer.exe"),
                let windows = WSLPaths.windowsPath(for: url, on: .wsl, which: which)
            else { return command(for: url, on: .linux, which: which) }
            return (explorer, [selecting(windows)])
        case .windows:
            return which("explorer.exe").map { ($0, [selecting(url.nativePath)]) }
        case .linux:
            guard let opener = which("xdg-open") ?? which("gio") ?? which("nautilus") else { return nil }
            let folder = url.deletingLastPathComponent().path
            return (opener, opener.hasSuffix("/gio") ? ["open", folder] : [folder])
        }
    }

    static func label(on platform: Platform = Platform.current) -> String {
        switch platform {
        case .macOS: return t("reveal in Finder")
        case .wsl, .windows: return t("show in Explorer")
        case .linux: return t("open the folder")
        }
    }

    /// 1 argument without a space after the comma, or Explorer opens its default folder.
    private static func selecting(_ path: String) -> String { "/select,\(path)" }
}
