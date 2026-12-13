import Foundation

/// Saves recovered styles in the library. A style edited there is kept, and the recovered one becomes
/// a new style.
struct RecoveredStyles {
    var library = TypLibrary.directory

    /// The fingerprint of every text saved here, 1 on a line.
    private var log: URL { library.appendingPathComponent("recovered.log") }

    private var written: [String] {
        guard let text = try? String(contentsOf: log, encoding: .utf8) else { return [] }
        return TextLines.of(text).filter { !$0.isEmpty }
    }

    private static func mark(_ bytes: Data) -> String { String(format: "%016llx", TypLibrary.fingerprint(bytes)) }

    /// An editable style with the TYP of this map, preferably one without edits.
    func style(ofMap map: URL) -> URL? {
        let wanted = TypLibrary.fingerprint(ofTypAt: map)
        guard wanted != 0 else { return nil }
        let taken = TypLibrary.contents(in: library).filter {
            TypLibrary.original(of: $0, library: library).map(TypLibrary.fingerprint(ofTypAt:)) == wanted
        }
        return taken.last { !isEdited($0) } ?? taken.last
    }

    /// Returns the style written: `typ`, or a new one where `typ` was edited.
    func save(_ text: String, to typ: URL) throws -> URL {
        guard TypLibrary.mayWrite(to: typ, library: library), isEdited(typ) else {
            try TypLibrary.save(text, to: typ, library: library)
            remember(typ)
            // No foreign numbers are left for the old list.
            if let stale = TypLibrary.sheet(of: typ, library: library) { FileTools.removeIfPresent(stale) }
            return typ
        }
        let name = typ.deletingPathExtension().lastPathComponent
        let new = try TypLibrary.adopt(source: text, named: name, from: typ, into: library)
        remember(new)
        carryOrigin(of: typ, to: new)
        return new
    }

    /// False for a text as kmap wrote it: decompiled from the original, or recovered.
    func isEdited(_ typ: URL) -> Bool {
        guard let bytes = try? Data(contentsOf: typ) else { return false }
        return !written.contains(Self.mark(bytes)) && bytes != imported(typ, as: bytes)
    }

    /// The text the import wrote. The header names the file it came from.
    private func imported(_ typ: URL, as bytes: Data) -> Data? {
        guard let original = TypLibrary.original(of: typ, library: library),
            let decoded = try? TypBinary.read(original)
        else { return nil }
        let lines = TextLines.of(TypSource.decoding([UInt8](bytes)).text)
        let origin = lines.lazy.compactMap(TypDecompiler.origin(inHeaderLine:)).first
        return TypSource.bytesOfWritten(TypDecompiler.source(decoded, origin: origin), codePage: decoded.codePage)
    }

    private func remember(_ typ: URL) {
        guard let bytes = try? Data(contentsOf: typ) else { return }
        let mark = Self.mark(bytes), known = written
        guard !known.contains(mark) else { return }
        try? FileTools.write((known + [mark]).joined(separator: "\n") + "\n", to: log)
    }

    /// The new style has the same original and the same map.
    private func carryOrigin(of typ: URL, to new: URL) {
        guard let original = TypLibrary.original(of: typ, library: library) else { return }
        let kept = TypLibrary.originalsDirectory(in: library)
            .appendingPathComponent(new.deletingPathExtension().lastPathComponent + ".typ")
        FileTools.removeIfPresent(kept)
        try? FileTools.copy(original, to: kept)
        guard let map = TypLibrary.importedSource(of: typ, library: library) else { return }
        TypLibrary.recordImport(
            from: map,
            to: new,
            fingerprint: TypLibrary.fingerprint(ofTypAt: original),
            note: "recovered",
            in: library
        )
    }
}
