import Foundation

/// Copies a TYP, or the TYP in a `.img`, into the library. A file there is never overwritten, as it
/// may be edited.
enum TypImport {
    /// To be called after the user has confirmed the rights, which are logged with the source.
    @discardableResult
    static func take(
        at url: URL,
        into directory: URL = TypLibrary.directory,
        on day: Date = Date()
    ) throws -> ImportedTyp {
        return try TypLibrary.alone(in: directory) {
            guard FileTools.exists(url) else { throw TypLibraryError.notFound(PathText.display(url)) }
            Folders.ensure(directory)
            let taken = try withTyp(of: url, in: directory) { try copy($0, of: url, into: directory, on: day) }
            TypImportLog.record(
                from: url,
                to: taken.url,
                at: day,
                fingerprint: taken.fingerprint,
                note: "rights confirmed by the user",
                in: directory
            )
            return taken
        }
    }

    /// The file itself, or a temporary copy of the TYP in a `.img`.
    private static func withTyp<T>(of url: URL, in directory: URL, _ body: (URL) throws -> T) throws -> T {
        guard ImgContainer.isImg(url) else { return try body(url) }
        guard ImgTyp.identity(in: url) != nil else { throw TypLibraryError.noTypInside(url.lastPathComponent) }
        let lifted = directory.appendingPathComponent(".lifting-\(UUID().uuidString).typ")
        defer { FileTools.removeIfPresent(lifted) }
        guard (try? ImgTyp.extract(from: url, to: lifted)) != nil else {
            throw TypLibraryError.failed(t("the TYP could not be extracted from %@", url.lastPathComponent))
        }
        return try body(lifted)
    }

    private static func copy(_ typ: URL, of url: URL, into directory: URL, on day: Date) throws -> ImportedTyp {
        guard let info = TypInfo.read(typ) else { throw TypLibraryError.notATyp(url.lastPathComponent) }
        let name = name(for: url, familyID: info.familyID)
        guard info.isBinary else {
            let destination = TypNames.dated(name, extension: "txt", in: directory, on: day)
            let taken = try copySource(typ, to: destination)
            TypKeptFiles.removeLeft(for: destination, library: directory)
            return taken
        }
        guard let decoded = try? TypBinaryReader.read(typ) else {
            let destination = TypNames.dated(name, extension: "typ", in: directory, on: day)
            try TypLibraryError.wrapping { try TypKeptFiles.copyBytes(of: typ, to: destination) }
            TypKeptFiles.removeLeft(for: destination, library: directory)
            throw TypLibraryError.failed(
                t(
                    "%@ could not be decoded — the copy %@ can be used in a build but not edited",
                    url.lastPathComponent,
                    PathText.display(destination)
                )
            )
        }
        let destination = TypNames.dated(name, extension: "txt", in: directory, on: day)
        let text = TypDecompiler.source(decoded, origin: url.lastPathComponent)
        try TypLibraryError.wrapping {
            try FileTools.write(TypEncoder.bytes(of: text, codePage: decoded.codePage), to: destination)
        }
        // Kept, as the source is a reconstruction.
        TypKeptFiles.keepOriginal(typ, for: destination, library: directory)
        return ImportedTyp(
            url: destination,
            decompiled: true,
            elements: decoded.all.count,
            refused: decoded.all.count - decoded.exactCount,
            original: TypKeptFiles.original(of: destination, library: directory),
            fingerprint: TypFingerprint.of(typ)
        )
    }

    /// With the family id, and for a `.img` with the folder of the map.
    private static func name(for url: URL, familyID: Int) -> String {
        let file = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent().lastPathComponent
        let stem = TypNames.stem(of: ImgContainer.isImg(url) ? "\(folder)-\(file)" : file)
        return stem.contains("\(familyID)") ? stem : "\(stem)-\(familyID)"
    }

    /// In its bytes where they are ASCII or in a page without a table, else as UTF-8 with a coding
    /// line.
    private static func copySource(_ typ: URL, to destination: URL) throws -> ImportedTyp {
        try TypLibraryError.wrapping {
            let bytes = try Data(contentsOf: typ)
            if bytes.allSatisfy({ $0 < 0x80 }) {
                try FileTools.write(bytes, to: destination)
            } else {
                let read = TypText(decoding: [UInt8](bytes))
                let written = TypEncoder.bytes(of: read.text, declaring: true, byteForByte: read.byteForByte)
                try FileTools.write(written, to: destination)
            }
        }
        return ImportedTyp(url: destination, fingerprint: TypFingerprint.of(typ))
    }
}
