import Foundation

/// Saves recovered styles in the library. An edited style is kept, and the recovered one is saved
/// as new.
struct RecoveredStyles {
    var library = TypLibrary.directory

    /// The fingerprint of every text saved here, 1 on a line.
    private var log: URL { library.appendingPathComponent("recovered.log") }

    /// Damaged lines of the log match nothing.
    private var written: [String] {
        guard let bytes = try? Data(contentsOf: log) else { return [] }
        return TextLines.of(String(decoding: bytes, as: UTF8.self))
    }

    /// An editable style with the TYP of this map, preferably one without edits.
    func style(ofMap map: URL) -> URL? {
        let wanted = TypFingerprint.of(map)
        guard wanted != 0 else { return nil }
        let taken = TypLibrary.contents(in: library).filter {
            TypKeptFiles.original(of: $0, library: library).map(TypFingerprint.of) == wanted
        }
        return taken.last { !isEdited($0) } ?? taken.last
    }

    /// Returns the style written: `typ`, or a new one where `typ` was edited.
    func save(_ text: String, to typ: URL) throws -> URL {
        return try TypLibrary.alone(in: library) {
            guard TypLibrary.mayWrite(to: typ, library: library), isEdited(typ) else {
                try TypLibrary.save(text, to: typ, library: library)
                remember(typ)
                // The recovered style has no foreign numbers, so the old list is obsolete.
                if let stale = TypKeptFiles.sheet(of: typ, library: library) { FileTools.removeIfPresent(stale) }
                return typ
            }
            let name = typ.deletingPathExtension().lastPathComponent
            // A file that does not read has no encoding to keep.
            let source = (try? Data(contentsOf: typ)) == nil ? nil : typ
            let new = try TypLibrary.adopt(source: text, named: name, from: source, into: library)
            remember(new)
            carryOrigin(of: typ, to: new)
            return new
        }
    }

    /// False for a text as written by kmap: decompiled from the original, or recovered. A file that
    /// does not read counts as edited.
    func isEdited(_ typ: URL) -> Bool {
        guard let bytes = try? Data(contentsOf: typ) else { return FileTools.exists(typ) }
        return !written.contains(Self.mark(bytes)) && bytes != imported(typ, as: bytes)
    }

    private static func mark(_ bytes: Data) -> String { String(format: "%016llx", FNV1a.hash(bytes)) }

    /// The text the import wrote. The header names the file it came from.
    private func imported(_ typ: URL, as bytes: Data) -> Data? {
        guard let original = TypKeptFiles.original(of: typ, library: library),
            let decoded = try? TypBinaryReader.read(original)
        else { return nil }
        let lines = TextLines.of(TypText(decoding: [UInt8](bytes)).text)
        let origin = lines.firstResult(TypSourceHeader.origin(in:))
        return TypEncoder.bytes(of: TypDecompiler.source(decoded, origin: origin), codePage: decoded.codePage)
    }

    private func remember(_ typ: URL) {
        guard let bytes = try? Data(contentsOf: typ) else { return }
        let mark = Self.mark(bytes)
        guard !written.contains(mark) else { return }
        var lines = Data()
        if FileTools.exists(log) {
            // A log that does not read is not overwritten.
            guard let known = try? Data(contentsOf: log) else { return }
            lines = known
        }
        if !lines.isEmpty, lines.last != 0x0A { lines.append(0x0A) }
        try? FileTools.write(lines + Data((mark + "\n").utf8), to: log)
    }

    /// The new style has the same original and the same map.
    private func carryOrigin(of typ: URL, to new: URL) {
        guard let original = TypKeptFiles.original(of: typ, library: library) else { return }
        TypKeptFiles.keepOriginal(original, for: new, library: library)
        guard let map = TypImportLog.source(of: typ, library: library) else { return }
        TypImportLog.record(
            from: map,
            to: new,
            fingerprint: TypFingerprint.of(original),
            note: "recovered",
            in: library
        )
    }
}
