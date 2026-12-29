import Foundation

/// The code pages of Garmin labels.
enum CodePage {
    /// UTF-8, which a TYP may declare instead of a single-byte page.
    static let utf8 = 65001

    static let westernEuropean = 1252
    static let cyrillic = 1251
    static let centralEuropean = 1250
    static let arabic = 1256

    /// The pages mkgmap accepts: the `cp<N>` of Java for the Windows and DOS pages of Garmin, and
    /// UTF-8. Another number stops the compile.
    static let mkgmapTakes = Set(
        [utf8, 437, 737, 775, 850, 852, 855, 857, 858, 860, 861, 862, 863, 864, 865, 866, 869, 874, 932, 936, 949, 950]
            + Array(1250...1258)
    )

    /// Degrees east from which map names are probably Cyrillic. Only for a warning.
    static let cyrillicMeridian = 19.0

    /// The pages with a table here. Any other is taken for Latin-1.
    static let supported = CodePageTables.all.keys.sorted()

    static func hasTable(_ page: Int) -> Bool { page == utf8 || CodePageTables.all[page] != nil }

    /// The page of a word: "cp1251", "1251" or "utf8". Nil for one without a table.
    static func named(_ name: String) -> Int? {
        let word = name.trimmingCharacters(in: .whitespaces).lowercased()
        if word == "utf8" || word == "utf-8" { return utf8 }
        return Int(word.hasPrefix("cp") ? String(word.dropFirst(2)) : word).flatMap { hasTable($0) ? $0 : nil }
    }
}
