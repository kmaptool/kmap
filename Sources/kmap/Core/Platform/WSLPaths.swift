import Foundation

/// Paths between Windows and WSL.
enum WSLPaths {
    /// Nil where Windows cannot reach `url`. On Windows it is the path itself.
    static func windowsPath(
        for url: URL,
        on platform: Platform = Platform.current,
        which: (String) -> String? = { ProgramSearch.which($0) },
        runner: (String, [String]) -> String? = { ProcessProbe.output($0, $1, timeout: 5) }
    ) -> String? {
        if platform.usesWindowsPaths { return url.nativePath }
        return translated(url.path, "-w", which, runner) ?? windowsPath(byDefault: url.path)
    }

    /// Nil where the Linux cannot reach it.
    static func linuxPath(
        fromWindows windows: String,
        which: (String) -> String? = { ProgramSearch.which($0) },
        runner: (String, [String]) -> String? = { ProcessProbe.output($0, $1, timeout: 5) }
    ) -> String? {
        if let path = translated(windows, "-u", which, runner), path.hasPrefix("/") { return path }
        return linuxPath(byDefault: windows)
    }

    /// `/mnt/<letter>/...` to `<LETTER>:\...`. Nil for any other: the name of the distribution in
    /// `\\wsl$\<name>\...` is available only from `wslpath`.
    static func windowsPath(byDefault path: String) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        // ["", "mnt", "e", ...]
        guard parts.count >= 3, parts[0].isEmpty, parts[1] == "mnt",
            parts[2].count == 1, let drive = parts[2].first, drive.isLetter
        else { return nil }
        return "\(drive.uppercased()):\\" + parts.dropFirst(3).joined(separator: "\\")
    }

    /// `<LETTER>:\...` to `/mnt/<letter>/...`. Nil for any other.
    static func linuxPath(byDefault windows: String) -> String? {
        let characters = Array(windows.trimmingCharacters(in: .whitespacesAndNewlines))
        guard characters.count >= 2, characters[1] == ":", characters[0].isLetter else { return nil }
        let rest = String(characters.dropFirst(2)).replacingOccurrences(of: "\\", with: "/")
        return "/mnt/\(characters[0].lowercased())/" + (rest.hasPrefix("/") ? String(rest.dropFirst()) : rest)
    }

    /// By `wslpath`, as `wsl.conf` may mount the drives elsewhere. Nil without it.
    private static func translated(
        _ path: String,
        _ option: String,
        _ which: (String) -> String?,
        _ runner: (String, [String]) -> String?
    ) -> String? {
        guard let wslpath = which("wslpath"),
            let out = runner(wslpath, [option, path])?.trimmingCharacters(in: .whitespacesAndNewlines)
        else { return nil }
        return out.isEmpty ? nil : out
    }
}
