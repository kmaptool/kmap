import Foundation

/// `unzip` for a zip, except on Windows, which has bsdtar. `tar` for a tarball.
struct Archive: Equatable {
    /// Else unzip waits at the terminal for the one of an encrypted entry.
    private static let noPassword = ["-P", ""]
    private static let known = Locked<Archive??>(nil)

    /// For a zip. Kept until `forget()`, as kmap can install unzip.
    static var current: Archive? { remembered { found() } }

    static var isAvailable: Bool { current != nil }

    let tool: ArchiveTool
    let path: String

    static func found(
        _ format: ArchiveFormat = .zip,
        on platform: Platform = Platform.current,
        which: (String) -> String? = { Platform.which($0) }
    ) -> Archive? {
        let tool: ArchiveTool = format == .zip && !platform.usesWindowsPaths ? .unzip : .tar
        return which(tool == .unzip ? "unzip" : "tar").map { Archive(tool: tool, path: $0) }
    }

    static func remembered(_ finding: () -> Archive?) -> Archive? {
        known.withLock { known in
            if let answer = known { return answer }
            let answer = finding()
            known = .some(answer)
            return answer
        }
    }

    static func forget() {
        known.withLock { $0 = nil }
    }

    static func missingNote(_ format: ArchiveFormat = .zip, on platform: Platform = Platform.current) -> String {
        if format == .tarGzip { return t("tar not found — it is needed to unpack the downloaded JDK") }
        switch platform {
        case .windows: return t("Windows 10 version 1803 and later include tar — this one has none")
        case .macOS, .linux, .wsl: return t("install with: %@", Platform.installHint(.unzip))
        }
    }

    /// The glob of exactly this entry.
    static func pattern(of entry: String) -> String {
        entry.reduce(into: "") { pattern, character in
            if "\\[]*?".contains(character) { pattern.append("\\") }
            pattern.append(character)
        }
    }

    /// 1 from unzip is a warning, with everything unpacked.
    func hasUnpacked(_ exitCode: Int32) -> Bool { exitCode == 0 || (tool == .unzip && exitCode == 1) }

    /// By the code of unzip. tar has no such code.
    func isDiskFull(_ exitCode: Int32) -> Bool { tool == .unzip && exitCode == 50 }

    func listing(of archive: URL) -> (executable: String, arguments: [String]) {
        switch tool {
        case .unzip: return (path, ["-l", archive.nativePath])
        case .tar: return (path, ["-tf", archive.nativePath])
        }
    }

    /// Prints the entry.
    func read(_ entry: String, from archive: URL) -> (executable: String, arguments: [String]) {
        switch tool {
        case .unzip: return (path, Self.noPassword + ["-p", archive.nativePath, entry])
        case .tar: return (path, ["-xOf", archive.nativePath, entry])
        }
    }

    /// - Parameter patterns: shell globs; none for all.
    func unpack(
        _ archive: URL,
        into directory: URL,
        matching patterns: [String] = []
    ) -> (executable: String, arguments: [String]) {
        switch tool {
        case .unzip:
            return (path, Self.noPassword + ["-q", "-o", archive.nativePath] + patterns + ["-d", directory.nativePath])
        case .tar:
            return (path, ["-xf", archive.nativePath, "-C", directory.nativePath] + patterns)
        }
    }
}
