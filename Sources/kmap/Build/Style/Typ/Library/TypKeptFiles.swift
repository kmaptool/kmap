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
        discard(sheetPlace(for: url, library: library))
        // An original may be imported from its own place.
        guard !file.sameFile(as: place) else { return }
        Folders.ensure(originalsDirectory(in: library))
        discard(place)
        try? copyBytes(of: file, to: place)
    }

    static func remove(of url: URL, library: URL) {
        for kept in [original(of: url, library: library), sheet(of: url, library: library)] {
            if let kept { discard(kept) }
        }
    }

    /// For a new file of the library, as files left by a style deleted by hand would count as its
    /// own. The same is for its line in the log.
    static func removeLeft(for new: URL, library: URL) {
        for place in [originalPlace(for: new, library: library), sheetPlace(for: new, library: library)] {
            discard(place)
        }
        TypImportLog.dropLeft(for: new, library: library)
    }

    static func move(from old: URL, to new: URL, library: URL) {
        carry(from: old, to: new, library: library) {
            unlock($0)
            try FileTools.move($0, to: $1)
        }
    }

    static func copy(from old: URL, to new: URL, library: URL) {
        carry(from: old, to: new, library: library, by: copyBytes)
    }

    /// Without the attributes: a locked copy could be neither changed nor deleted.
    static func copyBytes(of file: URL, to place: URL) throws { try FileTools.write(Data(contentsOf: file), to: place) }

    private static func discard(_ file: URL) {
        unlock(file)
        FileTools.removeIfPresent(file)
    }

    /// Older versions of kmap copied the lock of a file too.
    private static func unlock(_ file: URL) {
        #if canImport(Darwin)
        try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file.path)
        #endif
    }

    private static func carry(from old: URL, to new: URL, library: URL, by carry: (URL, URL) throws -> Void) {
        removeLeft(for: new, library: library)
        if let kept = original(of: old, library: library) {
            try? carry(kept, originalPlace(for: new, library: library))
        }
        if let kept = sheet(of: old, library: library) { try? carry(kept, sheetPlace(for: new, library: library)) }
    }

    private static func originalPlace(for url: URL, library: URL) -> URL {
        originalsDirectory(in: library).appendingPathComponent(stem(of: url) + ".typ")
    }

    private static func sheetPlace(for url: URL, library: URL) -> URL {
        sheetsDirectory(in: library).appendingPathComponent(stem(of: url) + ".txt")
    }

    private static func stem(of url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    private static func existing(_ url: URL) -> URL? { FileTools.exists(url) ? url : nil }
}
