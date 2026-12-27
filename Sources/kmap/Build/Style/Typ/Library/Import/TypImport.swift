import Foundation

extension TypLibrary {
    // MARK: Taking a copy

    enum ImportError: LocalizedError {
        case notFound(String)
        case notATyp(String)
        case noTypInside(String)
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .notFound(let path): return t("%@: no such file", path)
            case .notATyp(let name): return t("%@ is neither a TYP nor a Garmin .img", name)
            case .noTypInside(let name): return t("%@ holds no TYP", name)
            case .failed(let why): return why
            }
        }
    }

    @discardableResult
    static func take(
        _ candidate: TypCandidate,
        into directory: URL = TypLibrary.directory,
        on day: Date = Date()
    ) throws -> Imported {
        try take(at: candidate.url, into: directory, on: day)
    }

    // MARK: Working with what is already held

    /// The untouched binary of a compiled import. A style made here, or imported as source, has
    /// none.
    static func original(of url: URL, library: URL = TypLibrary.directory) -> URL? {
        // A compiled entry is its own original: one kept under its name is of a text entry.
        guard url.pathExtension.lowercased() == "txt" else { return nil }
        let kept = originalsDirectory(in: library)
            .appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".typ")
        return FileTools.exists(kept) ? kept : nil
    }

    /// From the kept binary. The edits of the entry are lost.
    @discardableResult
    static func restore(_ url: URL, library: URL = TypLibrary.directory) throws -> URL {
        guard mayWrite(to: url, library: library) else {
            throw ImportError.failed("\(Paths.display(url)) is not in kmap's TYP library")
        }
        guard let kept = original(of: url, library: library) else {
            throw ImportError.failed(
                t("this style has no original kept — nothing was imported to go back to")
            )
        }
        guard let decoded = try? TypBinary.read(kept) else {
            throw ImportError.failed(t("%@ could not be decoded", kept.lastPathComponent))
        }
        let text = TypDecompiler.source(decoded, origin: kept.lastPathComponent)
        do {
            try FileTools.write(TypSource.bytesOfWritten(text, codePage: decoded.codePage), to: url)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }
        return url
    }

    /// Where imported binaries are kept: a subfolder, so that they are not in the listing. The
    /// source is a reconstruction, and the original builds even where the decoder refused it.
    static func originalsDirectory(in directory: URL = TypLibrary.directory) -> URL {
        directory.appendingPathComponent("originals", isDirectory: true)
    }

    /// Copies a TYP, or the TYP in a `.img`, and returns the place of the copy. A taken name gets a
    /// date or a number. Called after the user has confirmed the rights, which the log of imports
    /// keeps with the source.
    @discardableResult
    static func take(
        at url: URL,
        into directory: URL = TypLibrary.directory,
        on day: Date = Date()
    ) throws -> Imported {
        let taken = try copied(from: url, into: directory, on: day)
        recordImport(
            from: url,
            to: taken.url,
            at: day,
            fingerprint: taken.fingerprint,
            note: "rights confirmed by the user",
            in: directory
        )
        return taken
    }

    private static func copied(from url: URL, into directory: URL, on day: Date) throws -> Imported {
        guard FileTools.exists(url) else { throw ImportError.notFound(Paths.display(url)) }
        Paths.ensure(directory)

        var binary = url
        var temporary: URL?
        if ImgContainer.isImg(url) {
            guard let identity = ImgContainer.typIdentity(in: url) else {
                throw ImportError.noTypInside(url.lastPathComponent)
            }
            _ = identity
            let scratch = directory.appendingPathComponent(".lifting-\(UUID().uuidString).typ")
            guard (try? ImgContainer.extractTYP(from: url, to: scratch)) != nil else {
                throw ImportError.failed("could not lift the TYP out of \(url.lastPathComponent)")
            }
            binary = scratch
            temporary = scratch
        }
        defer { if let temporary { FileTools.removeIfPresent(temporary) } }

        guard let info = TypInfo.read(binary) else {
            throw ImportError.notATyp(url.lastPathComponent)
        }
        // Here, where the bytes are at hand and before anything is written.
        let mark = fingerprint(ofTypAt: binary)

        let stem = FileTools.slugify(
            ImgContainer.isImg(url)
                ? "\(url.deletingLastPathComponent().lastPathComponent)-"
                    + url.deletingPathExtension().lastPathComponent
                : url.deletingPathExtension().lastPathComponent
        )
        let base = stem.contains("\(info.familyID)") ? stem : "\(stem)-\(info.familyID)"

        // Source is copied as it is: nothing to decompile, no original to keep.
        guard info.isBinary else {
            let destination = datedName(base, extension: "txt", in: directory, on: day)
            do {
                // Byte for byte where the bytes read alike in any code page or kmap cannot read the
                // page, else as UTF-8 with the line for it.
                let bytes = try Data(contentsOf: binary)
                if bytes.allSatisfy({ $0 < 0x80 }) {
                    try FileTools.copy(binary, to: destination)
                } else {
                    let read = TypSource.decoding([UInt8](bytes))
                    try FileTools.write(
                        TypSource.bytesToWrite(read.text, declaring: true, byteForByte: read.byteForByte),
                        to: destination
                    )
                }
            } catch {
                throw ImportError.failed(error.localizedDescription)
            }
            return Imported(
                url: destination,
                decompiled: false,
                elements: 0,
                refused: 0,
                original: nil,
                fingerprint: mark
            )
        }

        // Decompiled, so that the entry is editable. The original is kept beside it, as the source
        // is a reconstruction.
        guard let decoded = try? TypBinary.read(binary) else {
            let destination = datedName(base, extension: "typ", in: directory, on: day)
            try? FileTools.copy(binary, to: destination)
            throw ImportError.failed(
                "\(url.lastPathComponent) could not be decoded — the copy at "
                    + "\(Paths.display(destination)) can still be built with, but not edited"
            )
        }

        let destination = datedName(base, extension: "txt", in: directory, on: day)
        let text = TypDecompiler.source(decoded, origin: url.lastPathComponent)
        do {
            try FileTools.write(TypSource.bytesOfWritten(text, codePage: decoded.codePage), to: destination)
        } catch {
            throw ImportError.failed(error.localizedDescription)
        }

        let originals = originalsDirectory(in: directory)
        Paths.ensure(originals)
        let kept = originals.appendingPathComponent(
            destination
                .deletingPathExtension().lastPathComponent + ".typ"
        )
        FileTools.removeIfPresent(kept)
        try? FileTools.copy(binary, to: kept)

        return Imported(
            url: destination,
            decompiled: true,
            elements: decoded.all.count,
            refused: decoded.all.count - decoded.exactCount,
            original: FileTools.exists(kept) ? kept : nil,
            fingerprint: mark
        )
    }

    /// With a date, not a number, where the plain name is taken: a 2nd import is usually a newer
    /// version. 2 imports in 1 day get a number too.
    static func datedName(
        _ base: String,
        extension suffix: String,
        in directory: URL,
        on day: Date = Date()
    ) -> URL {
        let plain = directory.appendingPathComponent("\(base).\(suffix)")
        guard taken(base, extension: suffix, in: directory) else { return plain }

        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd"
        // Fixed locale, local calendar: the same text whatever the language of the computer.
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = TimeZone.current
        return freeName(
            "\(base)-\(stamp.string(from: day))",
            extension: suffix,
            in: directory
        )
    }

    static func freeName(
        _ base: String,
        extension suffix: String,
        in directory: URL
    ) -> URL {
        var stem = base
        var counter = 2
        while taken(stem, extension: suffix, in: directory) {
            stem = "\(base)-\(counter)"
            counter += 1
        }
        return directory.appendingPathComponent("\(stem).\(suffix)")
    }

    /// By the name without the extension, as the id of a style and its kept original: `.typ` and
    /// `.txt` of 1 name would be 1 style. `Foo Bar.typ` takes `foo-bar` too, its id.
    private static func taken(_ stem: String, extension suffix: String, in directory: URL) -> Bool {
        let kinds = ["typ", "txt"].contains(suffix.lowercased()) ? ["typ", "txt"] : [suffix]
        if kinds.contains(where: { FileTools.exists(directory.appendingPathComponent("\(stem).\($0)")) }) {
            return true
        }
        let id = FileTools.slugify(stem)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let ids = names.compactMap { name -> String? in
            let file = URL(fileURLWithPath: name)
            guard kinds.contains(file.pathExtension.lowercased()) else { return nil }
            return FileTools.slugify(file.deletingPathExtension().lastPathComponent)
        }
        // And the numbers that distinguish 2 files of 1 id, which a profile may have saved.
        let numbered = Dictionary(grouping: ids, by: { $0 }).flatMap { slug, files in
            files.count > 1 ? (2...files.count).map { "\(slug)-\($0)" } : []
        }
        return ids.contains(id) || numbered.contains(id)
    }
}
