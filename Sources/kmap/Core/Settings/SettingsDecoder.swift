import Foundation

/// Reads the settings file, of any version and damaged too.
enum SettingsDecoder {
    /// Keeps every field that reads, and every such entry of a list or a table.
    ///
    /// The synthesized decoder throws on a missing key even where the property has a default, so an
    /// older file is laid over the defaults.
    /// - Returns: the settings, and the content without what was dropped. `isWhole` is false where
    ///   something was.
    static func decode(_ data: Data) -> (settings: Settings, content: Data, isWhole: Bool)? {
        if let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            return (migrated(decoded), data, true)
        }
        guard let stored = object(data), let defaults = (try? JSONEncoder().encode(Settings.default)).flatMap(object)
        else { return nil }

        func read(_ object: [String: Any]) -> Settings? {
            (try? JSONSerialization.data(withJSONObject: object))
                .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
        }

        var merged = defaults, content = stored, isWhole = true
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
            content[key] = merged[key]
        }
        guard let settings = read(merged) else { return nil }
        guard !isWhole else { return (migrated(settings), data, true) }
        return (try? JSONSerialization.data(withJSONObject: content)).map { (migrated(settings), $0, false) }
    }

    /// Replaces stored values that are old defaults and not choices.
    static func migrated(_ settings: Settings) -> Settings {
        var out = settings
        if out.maxNodesPerTile == 3_500_000 { out.maxNodesPerTile = Settings.default.maxNodesPerTile }
        return out
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
