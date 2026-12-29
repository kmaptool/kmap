import Foundation

/// The signs of keys in a text. A Windows console has no glyphs for them, so there they are words.
enum KeyNames {
    static func shown(in text: String) -> String {
        #if os(Windows)
        return spelled(in: text)
        #else
        return text
        #endif
    }

    static func spelled(in text: String) -> String {
        guard text.contains("\u{23CE}") || text.contains("\u{21E5}") else { return text }
        return text.replacingOccurrences(of: "\u{23CE}", with: "Enter")
            .replacingOccurrences(of: "\u{21E5}", with: "Tab")
    }
}
