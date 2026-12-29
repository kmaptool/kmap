import Foundation

/// Changes a style of the library with all the files kept for it. A file outside the library is
/// refused.
enum TypEntry {
    static func delete(_ url: URL, library: URL = TypLibrary.directory) throws {
        try TypLibrary.alone(in: library) {
            try requireOwn(url, library)
            guard FileTools.exists(url) else { return }
            try TypLibraryError.wrapping { try FileTools.remove(url) }
            TypKeptFiles.remove(of: url, library: library)
            TypImportLog.carry(url, to: nil, library: library)
        }
    }

    /// Keeps the extension. The id comes from the name, so a renamed default style is the default
    /// no more.
    @discardableResult
    static func rename(_ url: URL, to name: String, library: URL = TypLibrary.directory) throws -> URL {
        return try TypLibrary.alone(in: library) {
            try requireOwn(url, library)
            let base = Slug.of(name)
            guard !base.isEmpty else { throw TypLibraryError.failed("a style needs a name") }
            guard base != url.deletingPathExtension().lastPathComponent.lowercased() else { return url }
            let destination = TypNames.free(base, extension: url.pathExtension, in: library, ignoring: url)
            guard destination != url else { return url }
            try TypLibraryError.wrapping { try FileTools.move(url, to: destination) }
            TypKeptFiles.move(from: url, to: destination, library: library)
            TypImportLog.carry(url, to: destination, library: library)
            return destination
        }
    }

    /// Under a dated name.
    @discardableResult
    static func duplicate(_ url: URL, library: URL = TypLibrary.directory, on day: Date = Date()) throws -> URL {
        return try TypLibrary.alone(in: library) {
            try requireOwn(url, library)
            let base = url.deletingPathExtension().lastPathComponent
            let destination = TypNames.dated(base, extension: url.pathExtension, in: library, on: day)
            try TypLibraryError.wrapping { try FileTools.copy(url, to: destination) }
            TypKeptFiles.copy(from: url, to: destination, library: library)
            return destination
        }
    }

    /// From the kept original. The edits are lost.
    @discardableResult
    static func restore(_ url: URL, library: URL = TypLibrary.directory) throws -> URL {
        return try TypLibrary.alone(in: library) {
            try requireOwn(url, library)
            guard let kept = TypKeptFiles.original(of: url, library: library) else {
                throw TypLibraryError.failed(t("this style has no original kept — nothing was imported to go back to"))
            }
            guard let decoded = try? TypBinaryReader.read(kept) else {
                throw TypLibraryError.failed(t("%@ could not be decoded", kept.lastPathComponent))
            }
            let text = TypDecompiler.source(decoded, origin: kept.lastPathComponent)
            try TypLibraryError.wrapping {
                try FileTools.write(TypEncoder.bytes(of: text, codePage: decoded.codePage), to: url)
            }
            return url
        }
    }

    private static func requireOwn(_ url: URL, _ library: URL) throws {
        guard TypLibrary.mayWrite(to: url, library: library) else {
            throw TypLibraryError.failed("\(PathText.display(url)) is not in kmap's TYP library")
        }
    }
}
