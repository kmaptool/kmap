import Foundation

/// Reads and writes the settings file. A damaged one is kept beside it.
enum SettingsFile {
    /// Keeps other runs out. Not to be nested.
    static func locked<T>(_ body: () throws -> T) rethrows -> T {
        try FileLock.holding(Paths.settingsFile.appendingPathExtension("lock"), body)
    }

    /// The first read of a run. What was read of a damaged file is written back at once, so that the
    /// next run finds it whole.
    static func opened() -> (settings: Settings?, damaged: URL?) {
        guard FileTools.exists(Paths.settingsFile) else { return (nil, nil) }
        // Written whole, so a whole one needs no lock.
        if let found = (try? Data(contentsOf: Paths.settingsFile)).flatMap(decode), found.isWhole {
            return (found.settings, nil)
        }
        return locked {
            var (settings, damaged) = load()
            // It does not open at all.
            if settings == nil, damaged == nil, FileTools.exists(Paths.settingsFile) { damaged = setAside() }
            if let settings, let damaged, damaged != Paths.settingsFile { try? write(settings) }
            return (settings, damaged)
        }
    }

    /// Nil settings where nothing was read. Called under `locked`.
    static func load() -> (settings: Settings?, damaged: URL?) {
        guard let data = try? Data(contentsOf: Paths.settingsFile) else { return (nil, nil) }
        let found = decode(data)
        if let found, found.isWhole { return (found.settings, nil) }
        return (found?.settings, setAside())
    }

    static func write(_ settings: Settings) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileTools.write(encoder.encode(settings), to: Paths.settingsFile)
    }

    /// Keeps every field that reads, and of a list or a table every entry that reads. `isWhole` is
    /// false where something was dropped.
    ///
    /// The synthesized decoder throws on a missing key even where the property has a default, so the
    /// file of an older version is laid over the defaults.
    static func decode(_ data: Data) -> (settings: Settings, isWhole: Bool)? {
        if let decoded = try? JSONDecoder().decode(Settings.self, from: data) { return (migrated(decoded), true) }
        guard let stored = object(data), let defaults = (try? JSONEncoder().encode(Settings.default)).flatMap(object)
        else { return nil }

        func read(_ object: [String: Any]) -> Settings? {
            (try? JSONSerialization.data(withJSONObject: object))
                .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
        }

        var merged = defaults, isWhole = true
        for (key, value) in stored.sorted(by: { $0.key < $1.key }) {
            func reads(_ value: Any) -> Bool { read(merged.merging([key: value]) { $1 }) != nil }
            if reads(value) {
                merged[key] = value
                continue
            }
            isWhole = false
            if let list = value as? [Any] {
                merged[key] = list.filter { reads([$0]) }
            } else if let table = value as? [String: Any] {
                merged[key] = table.filter { reads([$0.key: $0.value]) }
            }
            if read(merged) == nil { merged[key] = defaults[key] }
        }
        return read(merged).map { (migrated($0), isWhole) }
    }

    /// Replaces stored values that are superseded defaults rather than choices. The former
    /// node-per-tile default is not one of the values the settings screen offers.
    static func migrated(_ settings: Settings) -> Settings {
        var out = settings
        if out.maxNodesPerTile == 3_500_000 { out.maxNodesPerTile = Settings.default.maxNodesPerTile }
        return out
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Returns where the file is now: the same place where it cannot be moved.
    private static func setAside() -> URL {
        let folder = Paths.settingsFile.deletingLastPathComponent()
        var aside = folder.appendingPathComponent("settings.unreadable.json"), number = 1
        while FileTools.exists(aside) {
            number += 1
            aside = folder.appendingPathComponent("settings.unreadable-\(number).json")
        }
        return (try? FileTools.move(Paths.settingsFile, to: aside)) == nil ? Paths.settingsFile : aside
    }
}
