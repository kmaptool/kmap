import Foundation

/// A comma-separated list of source ids, in the order the sources are tried.
struct DEMSourceList {
    /// Ids as older settings have them.
    private static let renamed = [
        "copernicus": CopernicusDEM.glo30.sourceID,
        "copernicus90": CopernicusDEM.glo90.sourceID
    ]

    let ids: [String]

    init(_ text: String) {
        var seen: Set<String> = []
        ids = text.lowercased().split(separator: ",").map { id in
            let id = id.trimmingCharacters(in: .whitespaces)
            return Self.renamed[id] ?? id
        }
        .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Every id a list may have, as the end of a sentence.
    static var knownIDs: String {
        let ids = DEMSources.all.map(\.sourceID)
        return ids.dropLast().joined(separator: ", ") + " or " + ids.suffix(1).joined()
    }

    var text: String { ids.joined(separator: ",") }
    var unknown: [String] { ids.filter { DEMSources.named($0) == nil } }
}
