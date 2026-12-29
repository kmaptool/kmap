import Foundation

enum RegionName {
    private static let entities = [
        ("&amp;", "&"), ("&nbsp;", " "), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">")
    ]

    /// Without HTML: a tag is a space, and a run of whitespace is 1.
    static func plain(_ raw: String) -> String {
        var out = ""
        var isInTag = false
        for character in raw {
            switch character {
            case "<": isInTag = true
            case ">": isInTag = false; out.append(" ")
            default: if !isInTag { out.append(character) }
            }
        }
        for (entity, character) in entities { out = out.replacingOccurrences(of: entity, with: character) }
        return out.split(separator: " ").joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
