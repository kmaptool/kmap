import Foundation

/// The files kept for a style: the compiled original of an import, and the sheet of an old recover.
/// In subfolders, so that neither is listed as a style.
enum TypKeptFiles {
    static func originalsDirectory(in library: URL = TypLibrary.directory) -> URL {
        library.appendingPathComponent("originals", isDirectory: true)
    }

    static func sheetsDirectory(in library: URL = TypLibrary.directory) -> URL {
        library.appendingPathComponent("recovered", isDirectory: true)
    }

    /// Nil for a style made here or imported as source, and for a compiled entry, which is its own
    /// original.
    static func original(of url: URL, library: URL = TypLibrary.directory) -> URL? {
        guard url.pathExtension.lowercased() == "txt" else { return nil }
        return existing(originalPlace(for: url, library: library))
    }

    /// The new numbers that old versions of recover wrote beside a style.
    static func sheet(of url: URL, library: URL = TypLibrary.directory) -> URL? {
        existing(sheetPlace(for: url, library: library))
    }

    static func keepOriginal(_ file: URL, for url: URL, library: URL) {
        let place = originalPlace(for: url, library: library)
        // An original may be imported from its own place.
        guard !file.sameFile(as: place) else { return }
        Folders.ensure(originalsDirectory(in: library))
        replace(place) { try FileTools.copy(file, to: $0) }
    }

    static func remove(of url: URL, library: URL) {
        for (kept, _) in places(from: url, to: url, library: library) { FileTools.removeIfPresent(kept) }
    }

    static func move(from old: URL, to new: URL, library: URL) {
        for (kept, place) in places(from: old, to: new, library: library) {
            replace(place) { try FileTools.move(kept, to: $0) }
        }
    }

    static func copy(from old: URL, to new: URL, library: URL) {
        for (kept, place) in places(from: old, to: new, library: library) {
            replace(place) { try FileTools.copy(kept, to: $0) }
        }
    }

    private static func originalPlace(for url: URL, library: URL) -> URL {
        originalsDirectory(in: library).appendingPathComponent(stem(of: url) + ".typ")
    }

    private static func sheetPlace(for url: URL, library: URL) -> URL {
        sheetsDirectory(in: library).appendingPathComponent(stem(of: url) + ".txt")
    }

    private static func stem(of url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    private static func existing(_ url: URL) -> URL? { FileTools.exists(url) ? url : nil }

    /// Every file kept for `old`, with its place for `new`.
    private static func places(from old: URL, to new: URL, library: URL) -> [(kept: URL, place: URL)] {
        let original = original(of: old, library: library).map { ($0, originalPlace(for: new, library: library)) }
        let sheet = sheet(of: old, library: library).map { ($0, sheetPlace(for: new, library: library)) }
        return [original, sheet].compactMap { $0 }
    }

    /// A file left by a style deleted by hand would be taken for that of the new style.
    private static func replace(_ place: URL, by write: (URL) throws -> Void) {
        FileTools.removeIfPresent(place)
        try? write(place)
    }
}
