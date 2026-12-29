import Foundation

/// The folder of TYPs that kmap may edit. A TYP on a mounted drive or in a `.img` is copied here
/// first.
enum TypLibrary {
    static var directory: URL { Paths.root.appendingPathComponent("typ", isDirectory: true) }

    /// Compiled or source, by name.
    static func contents(in directory: URL = TypLibrary.directory) -> [URL] {
        ((try? FolderListing.entries(of: directory, options: .skipsHiddenFiles)) ?? [])
            .filter { ["typ", "txt"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func holds(familyID: Int, productID: Int) -> Bool {
        contents().contains { url in
            guard let info = TypInfo.read(url) else { return false }
            return info.familyID == familyID && info.productID == productID
        }
    }

    /// False for the products of others, and for the TYP of kmap, which every build rewrites.
    static func mayWrite(to url: URL, library: URL = TypLibrary.directory) -> Bool {
        url.standardizedFileURL.deletingLastPathComponent().path == library.standardizedFileURL.path
    }

    /// Keeps other runs out, which could take the same free name or overwrite the change.
    static func alone<T>(in library: URL, _ body: () throws -> T) rethrows -> T {
        Folders.ensure(Paths.locks)
        return try FileLock.holding(FolderLock.url("library-", for: library), body)
    }

    /// Changes the current file, which may have changed since a screen read it.
    static func edit(
        _ url: URL,
        library: URL = TypLibrary.directory,
        _ change: (TypSource) throws -> String
    ) throws {
        try alone(in: library) {
            guard FileTools.exists(url) else { throw TypLibraryError.notFound(PathText.display(url)) }
            guard let source = TypSource.read(url) else {
                throw TypLibraryError.failed(t("%@ could not be decoded", url.lastPathComponent))
            }
            try save(try change(source), to: url, library: library)
        }
    }

    /// In the encoding and the line ends of the file.
    /// - Throws: `TypLibraryError.failed` outside the library.
    static func save(_ text: String, to url: URL, library: URL = TypLibrary.directory) throws {
        try alone(in: library) {
            guard mayWrite(to: url, library: library) else {
                throw TypLibraryError.failed(
                    "\(PathText.display(url)) is outside kmap's TYP library, which is the only "
                        + "place kmap writes a TYP — take an editable copy first"
                )
            }
            try write(text, to: url, named: url.lastPathComponent, as: url)
        }
    }

    /// Adds a TYP source under a free name, as an editable copy of a built-in style.
    /// - Parameter original: the file the text came from, whose encoding is kept.
    @discardableResult
    static func adopt(
        source text: String,
        named name: String,
        from original: URL? = nil,
        into directory: URL = TypLibrary.directory
    ) throws -> URL {
        return try alone(in: directory) {
            Folders.ensure(directory)
            let destination = TypNames.free(Slug.of(name), extension: "txt", in: directory)
            try write(text, to: destination, named: name, as: original)
            return destination
        }
    }

    /// Without sections: the device draws the types without one its own way.
    @discardableResult
    static func create(
        named name: String,
        familyID: Int = 6324,
        productID: Int = 1,
        codePage: Int = CodePage.westernEuropean,
        into library: URL = TypLibrary.directory
    ) throws -> URL {
        return try alone(in: library) {
            let base = Slug.of(name)
            guard !base.isEmpty else { throw TypLibraryError.failed("a style needs a name") }
            Folders.ensure(library)
            let text = """
                ; -*- coding: UTF-8 -*-
                ; \(name)
                ;
                ; A style started from nothing. Every type kmap emits is listed on this style's
                ; coverage screen; the ones with no section here are drawn by the device, and
                ; adding a section is what takes one off that list.

                [_id]
                FID=\(familyID)
                ProductCode=\(productID)
                CodePage=\(codePage)
                [end]

                [_drawOrder]
                ; A polygon missing from this table is not drawn at all, whatever section it has.
                ; Adding a polygon through kmap puts it here too.
                [end]

                """
            let destination = TypNames.free(base, extension: "txt", in: library)
            try TypLibraryError.wrapping { try FileTools.write(text, to: destination) }
            return destination
        }
    }

    /// - Parameter original: a file whose encoding and line ends are kept.
    private static func write(_ text: String, to url: URL, named name: String, as original: URL?) throws {
        let was = original.flatMap { try? Data(contentsOf: $0) }.map { [UInt8]($0) } ?? []
        let byteForByte = TypText(decoding: was).byteForByte
        // 1 byte per character: a Cyrillic label in a Baltic style would become `?`.
        if byteForByte, let lost = text.unicodeScalars.first(where: { $0.value > 0xFF }) {
            throw TypLibraryError.failed(
                t("%@ is kept in a code page kmap cannot read, which has no room for %@", name, String(lost))
            )
        }
        let bytes = TypEncoder.bytes(of: ended(text, as: was), byteForByte: byteForByte)
        try TypLibraryError.wrapping { try FileTools.write(bytes, to: url) }
    }

    /// An edit joins the lines with LF.
    private static func ended(_ text: String, as original: [UInt8]) -> String {
        guard zip(original, original.dropFirst()).contains(where: { $0 == 0x0D && $1 == 0x0A }) else { return text }
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
    }
}
