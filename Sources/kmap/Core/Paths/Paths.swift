import Foundation

/// Everything but the finished maps is under `root`.
enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser

    /// `KMAP_ROOT` sets it, except in a test, which would change and delete the files there.
    static let root: URL = {
        if TestRun.isOn { return TestRun.root }
        if let told = ProcessInfo.processInfo.environment["KMAP_ROOT"], !told.isEmpty {
            return URL(fileURLWithPath: (told as NSString).expandingTildeInPath, isDirectory: true)
        }
        return defaultRoot()
    }()

    static var settingsFile: URL { root.appendingPathComponent("settings.json") }

    static var cache: URL { folder("cache") }
    static var indexCache: URL { cache.appendingPathComponent("geofabrik-index.json") }
    static var pbfCache: URL { cache.appendingPathComponent("pbf", isDirectory: true) }
    static var polyCache: URL { cache.appendingPathComponent("poly", isDirectory: true) }
    static var hgtCache: URL { cache.appendingPathComponent("hgt", isDirectory: true) }

    static var tools: URL { folder("tools") }
    /// Optional. Without it mkgmap makes the sea from the coastline in the extract, which is
    /// unreliable at its edges.
    static var seaData: URL { tools.appendingPathComponent("sea-latest.zip") }
    /// Optional. Without it mkgmap guesses the city and the region of an address.
    static var boundsData: URL { tools.appendingPathComponent("bounds-latest.zip") }

    static var styles: URL { folder("styles") }
    static var work: URL { folder("work") }
    /// Lock files that keep 2 runs from the same work.
    static var locks: URL { folder("locks") }
    static var logs: URL { folder("logs") }

    static var defaultOutput: URL { defaultOutput() }

    /// `~/.kmap` on Unix, `%LOCALAPPDATA%\kmap` on Windows, which is not copied over a network as
    /// the roaming profile is.
    static func defaultRoot(
        _ platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        guard platform == .windows else { return home.appendingPathComponent(".kmap", isDirectory: true) }
        let local =
            directory("LOCALAPPDATA", in: environment, on: platform)
            ?? home.appendingPathComponent("AppData/Local", isDirectory: true)
        return local.appendingPathComponent("kmap", isDirectory: true)
    }

    /// `~/kmap` on Unix, `Documents\kmap` on Windows.
    static func defaultOutput(
        _ platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        guard platform == .windows else { return home.appendingPathComponent("kmap", isDirectory: true) }
        return (directory("USERPROFILE", in: environment, on: platform) ?? home)
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("kmap", isDirectory: true)
    }

    static func cachedExtract(forRegion id: String) -> URL {
        pbfCache.appendingPathComponent("\(Slug.of(id)).osm.pbf")
    }

    /// Makes the folders. May be called repeatedly.
    static func bootstrap() {
        for folder in [root, cache, pbfCache, hgtCache, tools, styles, work, logs] { Folders.ensure(folder) }
    }

    private static func folder(_ name: String) -> URL { root.appendingPathComponent(name, isDirectory: true) }

    /// Nil where the variable is absent or empty.
    private static func directory(
        _ variable: String,
        in environment: [String: String],
        on platform: Platform
    ) -> URL? {
        guard let path = environment.variable(variable, on: platform), !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}
