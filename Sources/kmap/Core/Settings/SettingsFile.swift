import Foundation

/// Reads and writes the settings file. A reading changes nothing on the disk.
enum SettingsFile {
    /// Keeps other runs out. Not to be nested.
    static func locked<T>(_ body: () throws -> T) rethrows -> T {
        try FileLock.holding(Paths.settingsFile.appendingPathExtension("lock"), body)
    }

    /// Not to be called under `locked`.
    static func opened() -> SettingsReading {
        switch read() {
        // Read while another run was replacing it, perhaps.
        case .damaged, .unopened: return locked(read)
        case let found: return found
        }
    }

    static func read() -> SettingsReading {
        let data: Data
        do {
            data = try Data(contentsOf: Paths.settingsFile)
        } catch {
            return FileTools.isTaken(Paths.settingsFile) ? .unopened(error) : .absent
        }
        guard let found = decode(data) else { return .damaged(nil, data) }
        return found.isWhole ? .whole(found.settings) : .damaged(found.settings, data)
    }

    /// The only place that writes the file, called under `locked`. One that cannot be opened is not
    /// replaced, a damaged one only once its content is kept beside it. A link stays a link: the file
    /// may be kept in a repository.
    /// - Parameter found: what is there now.
    /// - Returns: where the content of a damaged file is kept.
    static func replace(_ found: SettingsReading, with settings: Settings) throws -> URL? {
        var copy: URL?
        switch found {
        case .absent, .whole: break
        case .damaged(_, let data): copy = try keep(data)
        case .unopened(let error): throw error
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileTools.write(encoder.encode(settings), to: FileTools.resolvingLinks(Paths.settingsFile))
        return copy
    }

    static func notOpened(_ error: Error) -> String {
        let target = try? FileManager.default.destinationOfSymbolicLink(atPath: Paths.settingsFile.path)
        let link = target.map { ", a link to \($0)," } ?? ""
        return "the settings file\(link) cannot be read: \(ErrorWords.of(error))"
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

    /// Replaces stored values that are old defaults, not choices. The old default of nodes per tile
    /// is not offered by the settings screen.
    static func migrated(_ settings: Settings) -> Settings {
        var out = settings
        if out.maxNodesPerTile == 3_500_000 { out.maxNodesPerTile = Settings.default.maxNodesPerTile }
        return out
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Under the first name that is free, or already holds the same.
    private static func keep(_ damaged: Data) throws -> URL {
        let folder = Paths.settingsFile.deletingLastPathComponent()
        var copy = folder.appendingPathComponent("settings.unreadable.json"), number = 1
        while FileTools.isTaken(copy) {
            if (try? Data(contentsOf: copy)) == damaged { return copy }
            number += 1
            copy = folder.appendingPathComponent("settings.unreadable-\(number).json")
        }
        try FileTools.write(damaged, to: copy)
        return copy
    }
}
