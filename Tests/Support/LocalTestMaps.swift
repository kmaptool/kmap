import Foundation

/// Paths of local maps the functional tests read, with the results they must produce.
/// Located by `KMAP_TEST_MAPS`, else `~/.kmap/test-maps.json`; the tests skip when the
/// file is absent.
///
/// ```json
/// { "suggestion": [ { "path": "...", "first": "region-id", "never": ["region-id"] } ],
///   "reader":     [ { "path": "...", "ground": [minLat, minLon, maxLat, maxLon],
///                     "elements": 0, "vertices": 0, "md5": "<hex>" } ] }
/// ```
struct LocalTestMaps: Decodable {
    private enum CodingKeys: String, CodingKey {
        case suggestion, reader, typ
    }

    let suggestion: [LocalTestMapSuggestion]
    let reader: [LocalTestMapReader]
    let typ: [LocalTestMapTyp]

    /// Any section may be absent.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        suggestion = try values.decodeIfPresent([LocalTestMapSuggestion].self, forKey: .suggestion) ?? []
        reader = try values.decodeIfPresent([LocalTestMapReader].self, forKey: .reader) ?? []
        typ = try values.decodeIfPresent([LocalTestMapTyp].self, forKey: .typ) ?? []
    }

    static var url: URL {
        if let named = ProcessInfo.processInfo.environment["KMAP_TEST_MAPS"] {
            return URL(fileURLWithPath: named)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".kmap/test-maps.json")
    }

    static func load() -> LocalTestMaps? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LocalTestMaps.self, from: data)
    }
}
