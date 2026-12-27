import Foundation

/// The paths of kmap. All but the finished maps is under `root`.
enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser

    /// `KMAP_ROOT` moves it; a test run uses `testRoot`.
    static var root: URL {
        if let told = ProcessInfo.processInfo.environment["KMAP_ROOT"], !told.isEmpty {
            return URL(
                fileURLWithPath: (told as NSString).expandingTildeInPath,
                isDirectory: true
            )
        }
        // Here, not in each test, so that no test writes the real settings.
        if isATestRun { return testRoot }
        return defaultRoot()
    }

    /// By a variable of Xcode, the process name `xctest` or a `.xctest` binary as argument 0.
    static let isATestRun: Bool = {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return true
        }
        if ProcessInfo.processInfo.processName == "xctest" { return true }
        return CommandLine.arguments.first?.contains(".xctest") ?? false
    }()

    /// 1 folder per run of the tests, removed at the end. A crashed run leaves it.
    static let testRoot: URL = {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kmap-tests-\(ProcessInfo.processInfo.processIdentifier)",
            isDirectory: true
        )
        atexit { try? FileManager.default.removeItem(at: Paths.testRoot) }
        return root
    }()

    /// `~/.kmap` on the Unixes, `%LOCALAPPDATA%\kmap` on Windows, which is not copied over a domain
    /// network as the roaming profile is.
    static func defaultRoot(
        _ platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        guard platform == .windows else {
            return home.appendingPathComponent(".kmap", isDirectory: true)
        }
        let local =
            environment.variable("LOCALAPPDATA", on: platform)
            .flatMap { $0.isEmpty ? nil : $0 }
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent("AppData/Local", isDirectory: true)
        return local.appendingPathComponent("kmap", isDirectory: true)
    }

    static var settingsFile: URL { root.appendingPathComponent("settings.json") }

    static var cache: URL { root.appendingPathComponent("cache", isDirectory: true) }
    static var indexCache: URL { cache.appendingPathComponent("geofabrik-index.json") }
    static var pbfCache: URL { cache.appendingPathComponent("pbf", isDirectory: true) }

    static func cachedExtract(forRegion id: String) -> URL {
        pbfCache.appendingPathComponent("\(FileTools.slugify(id)).osm.pbf")
    }
    static var polyCache: URL { cache.appendingPathComponent("poly", isDirectory: true) }
    static var hgtCache: URL { cache.appendingPathComponent("hgt", isDirectory: true) }

    static var tools: URL { root.appendingPathComponent("tools", isDirectory: true) }
    /// Optional. Without it mkgmap makes the sea from the coastline in the extract, which is
    /// unreliable at its edges.
    static var seaData: URL { tools.appendingPathComponent("sea-latest.zip") }
    /// Optional. Without it mkgmap guesses the city and the region of an address.
    static var boundsData: URL { tools.appendingPathComponent("bounds-latest.zip") }

    static var styles: URL { root.appendingPathComponent("styles", isDirectory: true) }
    static var work: URL { root.appendingPathComponent("work", isDirectory: true) }
    /// Lock files that keep 2 runs from the same work.
    static var locks: URL { root.appendingPathComponent("locks", isDirectory: true) }
    static var logs: URL { root.appendingPathComponent("logs", isDirectory: true) }

    /// `~/kmap` on the Unixes, `Documents\kmap` on Windows, where people look for their files.
    static var defaultOutput: URL { defaultOutput() }

    static func defaultOutput(
        _ platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        guard platform == .windows else {
            return home.appendingPathComponent("kmap", isDirectory: true)
        }
        let profile =
            environment.variable("USERPROFILE", on: platform)
            .flatMap { $0.isEmpty ? nil : $0 }
            .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? home
        return profile.appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("kmap", isDirectory: true)
    }

    /// May be called repeatedly.
    static func bootstrap() {
        for dir in [root, cache, pbfCache, hgtCache, tools, styles, work, logs] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    /// Ignores errors.
    static func ensure(_ url: URL) { try? make(url) }

    /// Before a write: its error is of a full disk, while that of the write would be only of a
    /// missing file.
    static func make(_ url: URL) throws {
        // Or a link to one.
        if FileTools.isDirectory(url) { return }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// With `~` for the home folder.
    static func display(_ url: URL) -> String {
        let p = url.path
        let h = home.path
        // The whole folder: /home/al is not the start of /home/alex.
        guard p == h || p.hasPrefix(h.hasSuffix("/") ? h : h + "/") else { return p }
        return "~" + p.dropFirst(h.hasSuffix("/") ? h.count - 1 : h.count)
    }

    /// Whether a typed path names 1 folder wherever kmap is started: from the root, a drive
    /// with its root, a share, or `~`. Windows' `D:foo` is relative to that drive's folder.
    static func isFullPath(_ typed: String) -> Bool {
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

    /// Without the spaces at the ends and the quotes of a path copied from Windows Explorer.
    private static func unquoted(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2,
            (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'"))
        else { return trimmed }
        return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    /// Expands a leading `~`, without the quotes of Windows Explorer.
    static func expand(_ path: String) -> URL {
        let trimmed = unquoted(path)
        if trimmed.hasPrefix("~") {
            return URL(fileURLWithPath: NSString(string: trimmed).expandingTildeInPath)
        }
        return URL(fileURLWithPath: trimmed)
    }
}
