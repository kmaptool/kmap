import Foundation

/// The names of the repairs on the map. All the details are in the name, the only field a receiver
/// always shows.
enum RepairLabel {
    /// For the point in the middle of the link: the obstacle, its height where known, and the
    /// length of the link. The words are in Assets/style-words.txt by the value of OSM.
    static func sign(_ what: String, _ metres: Double, _ height: Float, _ language: String) -> String {
        let words = StyleWords(cyrillic: language == "ru")
        let unit = language == "ru" ? "м" : "m"
        let key = "repair." + (what.isEmpty ? "obstacle" : what)
        var name = words(StyleWords.knows(key) ? key : "repair.obstacle")
        if height.isFinite {
            name += String(
                format: language == "ru" ? " высотой %.1f %@" : " %.1f %@ high",
                height,
                unit
            )
        }
        return String(format: language == "ru" ? "%@, длина %.2f %@" : "%@, %.2f %@ long", name, metres, unit)
    }

    /// For the link: the same words after its own.
    static func link(_ what: String, _ metres: Double, _ height: Float, _ language: String) -> String {
        let inner = sign(what, metres, height, language)
        let lowered = inner.prefix(1).lowercased() + inner.dropFirst()
        return language == "ru"
            ? "Перемычка (достроена, \(lowered))"
            : "Repaired link (\(lowered))"
    }
}
