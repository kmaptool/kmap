import Foundation

/// The folder of TYPs that kmap may edit. A TYP on a mounted drive or in a `.img` is of the product
/// it came with, so it is copied first. An import never overwrites a file here, which may be
/// edited.
enum TypLibrary {
    static var directory: URL { Paths.root.appendingPathComponent("typ", isDirectory: true) }

    /// TYPs extracted from `.img` files by old versions. Left in place and not listed: each is also
    /// in the folder above.
    static var legacyExtractedDirectory: URL {
        directory.appendingPathComponent("extracted", isDirectory: true)
    }

    // MARK: What is in the library

    /// Compiled or source, by name.
    /// - Parameter directory: for the tests.
    static func contents(in directory: URL = TypLibrary.directory) -> [URL] {
        let found =
            (try? FileTools.entries(of: directory, options: .skipsHiddenFiles)) ?? []
        return
            found
            .filter { ["typ", "txt"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func holds(familyID: Int, productID: Int) -> Bool {
        contents().contains { url in
            guard let info = TypInfo.read(url) else { return false }
            return info.familyID == familyID && info.productID == productID
        }
    }

    // MARK: Writing

    /// Whether the file is in the library. Every write goes through this: outside are the products
    /// of others, and the TYP of kmap, which every build rewrites.
    static func mayWrite(to url: URL, library: URL = TypLibrary.directory) -> Bool {
        url.standardizedFileURL.deletingLastPathComponent().path
            == library.standardizedFileURL.path
    }

    /// - Throws: `ImportError.failed` outside the library.
    static func save(
        _ text: String,
        to url: URL,
        library: URL = TypLibrary.directory
    ) throws {
        guard mayWrite(to: url, library: library) else {
            throw ImportError.failed(
                "\(Paths.display(url)) is outside kmap's TYP library, which is the only "
                    + "place kmap writes a TYP — take an editable copy first"
            )
        }
        do {
            // See `bytesToWrite`; Windows line ends are kept.
            let was = (try? Data(contentsOf: url)).map { [UInt8]($0) } ?? []
            let byteForByte = TypSource.decoding(was).byteForByte
            let ended = endedAs(was, text)
            try refuseWhatThePageCannotHold(ended, in: url.lastPathComponent, byteForByte: byteForByte)
            try FileTools.write(TypSource.bytesToWrite(ended, byteForByte: byteForByte), to: url)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
    }

    /// Puts TYP source into the library under a free name, as for a built-in style, which every
    /// build rewrites. Returns the place.
    /// - Parameter original: the file the text came from, whose encoding is kept.
    @discardableResult
    static func adopt(
        source text: String,
        named name: String,
        from original: URL? = nil,
        into directory: URL = TypLibrary.directory
    ) throws -> URL {
        Paths.ensure(directory)
        let destination = freeName(FileTools.slugify(name), extension: "txt", in: directory)
        let was = original.flatMap { try? Data(contentsOf: $0) }.map { [UInt8]($0) } ?? []
        let byteForByte = TypSource.decoding(was).byteForByte
        let ended = endedAs(was, text)
        try refuseWhatThePageCannotHold(ended, in: name, byteForByte: byteForByte)
        do {
            try FileTools.write(TypSource.bytesToWrite(ended, byteForByte: byteForByte), to: destination)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
        return destination
    }

    /// `text`, joined by edits with LF, in the line ends of the file it came from.
    private static func endedAs(_ original: [UInt8], _ text: String) -> String {
        guard zip(original, original.dropFirst()).contains(where: { $0 == 0x0D && $1 == 0x0A }) else { return text }
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
    }

    /// A file kept byte for byte has 1 byte per character: one outside the page, as a Cyrillic
    /// label in a Baltic style, would become `?`.
    private static func refuseWhatThePageCannotHold(_ text: String, in name: String, byteForByte: Bool) throws {
        guard byteForByte, let lost = text.unicodeScalars.first(where: { $0.value > 0xFF }) else { return }
        throw ImportError.failed(
            t("%@ is kept in a code page kmap cannot read, which has no room for %@", name, String(lost))
        )
    }

    // MARK: Managing what is in it

    /// With its kept original and its sheet. Refuses a file outside the library.
    static func delete(_ url: URL, library: URL = TypLibrary.directory) throws {
        guard mayWrite(to: url, library: library) else {
            throw ImportError.failed("\(Paths.display(url)) is not in kmap's TYP library")
        }
        guard FileTools.exists(url) else { return }
        do {
            try FileTools.remove(url)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
        if let original = original(of: url, library: library) { FileTools.removeIfPresent(original) }
        if let kept = sheet(of: url, library: library) { FileTools.removeIfPresent(kept) }
        carryImport(of: url, to: nil, library: library)
    }

    /// Keeps the extension and returns the new place. The id comes from the name, so a renamed
    /// default style is not the default any more.
    @discardableResult
    static func rename(
        _ url: URL,
        to name: String,
        library: URL = TypLibrary.directory
    ) throws -> URL {
        guard mayWrite(to: url, library: library) else {
            throw ImportError.failed("\(Paths.display(url)) is not in kmap's TYP library")
        }
        let base = FileTools.slugify(name)
        guard !base.isEmpty else { throw ImportError.failed("a style needs a name") }
        // Its own name is not taken by another.
        guard base != url.deletingPathExtension().lastPathComponent.lowercased() else { return url }
        let destination = freeName(base, extension: url.pathExtension, in: library)
        guard destination != url else { return url }
        do {
            try FileTools.move(url, to: destination)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
        // The kept original goes along.
        let originals = originalsDirectory(in: library)
        if let was = original(of: url, library: library) {
            let now = originals.appendingPathComponent(
                destination.deletingPathExtension().lastPathComponent + ".typ"
            )
            FileTools.removeIfPresent(now)
            try? FileTools.move(was, to: now)
        }
        // So does the recovered sheet.
        if let kept = sheet(of: url, library: library) {
            let now = sheetsDirectory(in: library).appendingPathComponent(
                destination.deletingPathExtension().lastPathComponent + ".txt"
            )
            FileTools.removeIfPresent(now)
            try? FileTools.move(kept, to: now)
        }
        carryImport(of: url, to: destination, library: library)
        return destination
    }

    /// Without sections: the device draws what the style does not cover, which the coverage screen
    /// lists.
    @discardableResult
    static func create(
        named name: String,
        familyID: Int = 6324,
        productID: Int = 1,
        codePage: Int = CodePage.westernEuropean,
        into library: URL = TypLibrary.directory
    ) throws -> URL {
        let base = FileTools.slugify(name)
        guard !base.isEmpty else { throw ImportError.failed("a style needs a name") }
        Paths.ensure(library)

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
        let destination = freeName(base, extension: "txt", in: library)
        do {
            try FileTools.write(text, to: destination)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
        return destination
    }

    static func isDirectory(_ url: URL) -> Bool {
        FileTools.isDirectoryItself(url)
    }

    /// Under a dated name, with a copy of its original.
    @discardableResult
    static func duplicate(
        _ url: URL,
        library: URL = TypLibrary.directory,
        on day: Date = Date()
    ) throws -> URL {
        guard mayWrite(to: url, library: library) else {
            throw ImportError.failed("\(Paths.display(url)) is not in kmap's TYP library")
        }
        let base = url.deletingPathExtension().lastPathComponent
        let destination = datedName(base, extension: url.pathExtension, in: library, on: day)
        do {
            try FileTools.copy(url, to: destination)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
        // Without an original the copy could not be restored.
        if let kept = original(of: url, library: library) {
            let beside = originalsDirectory(in: library).appendingPathComponent(
                destination.deletingPathExtension().lastPathComponent + ".typ"
            )
            try? FileTools.copy(kept, to: beside)
        }
        if let kept = sheet(of: url, library: library) {
            let beside = sheetsDirectory(in: library).appendingPathComponent(
                destination.deletingPathExtension().lastPathComponent + ".txt"
            )
            try? FileTools.copy(kept, to: beside)
        }
        return destination
    }
}
