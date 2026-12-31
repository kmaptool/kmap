import Foundation

/// The origin of every style of the library, 1 import on a line: `time, name, fingerprint or -,
/// source, note`, by tabs. Old lines have no fingerprint.
enum TypImportLog {
    static func file(in library: URL = TypLibrary.directory) -> URL {
        library.appendingPathComponent("imported.log")
    }

    /// A failure is ignored, as the import itself was made.
    static func record(
        from source: URL,
        to destination: URL,
        at when: Date = Date(),
        fingerprint: UInt64 = 0,
        note: String,
        in library: URL = TypLibrary.directory
    ) {
        let mark = fingerprint == 0 ? "-" : String(format: "%016llx", fingerprint)
        Folders.ensure(library)
        append([line([stamp(when), destination.lastPathComponent, mark, source.path, note])], library)
    }

    /// Nil where the file is gone or is no Garmin container.
    static func source(of entry: URL, library: URL = TypLibrary.directory) -> URL? {
        guard let path = path(of: entry, library) else { return nil }
        let source = URL(fileURLWithPath: path)
        return FileTools.exists(source) && ImgContainer.isImg(source) ? source : nil
    }

    /// Moves the source of a style to its new name, or drops it for nil: a later style of the name
    /// has another.
    static func carry(_ entry: URL, to moved: URL?, library: URL = TypLibrary.directory) {
        guard FileTools.exists(file(in: library)) else { return }
        var lines: [String] = []
        if let moved, var fields = latest(of: entry, atLeast: 2, library) {
            fields[1] = moved.lastPathComponent
            lines.append(line(fields))
        }
        let what = moved == nil ? "deleted" : "renamed"
        append(lines + [line([stamp(Date()), entry.lastPathComponent, "-", "", what])], library)
    }

    /// For a new style: the source of a style of its name that was deleted by hand is not its own.
    static func dropLeft(for new: URL, library: URL) {
        if path(of: new, library) != nil { carry(new, to: nil, library: library) }
    }

    /// Nil where the style was deleted or renamed.
    private static func path(of entry: URL, _ library: URL) -> String? {
        guard let fields = latest(of: entry, atLeast: 3, library) else { return nil }
        // Not by the number of columns or a slash: a Windows path has no slash at its start.
        let path = isFingerprint(fields[2]) ? fields.dropFirst(3).first : fields[2]
        return path.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func latest(of entry: URL, atLeast count: Int, _ library: URL) -> [String]? {
        guard let text = try? String(contentsOf: file(in: library), encoding: .utf8) else { return nil }
        return TextLines.of(text).lazy.reversed()
            .map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
            .first { $0.count >= count && $0[1] == entry.lastPathComponent }
    }

    private static func line(_ fields: [String]) -> String { fields.joined(separator: "\t") + "\n" }

    private static func stamp(_ when: Date) -> String { ISO8601DateFormatter().string(from: when) }

    /// Writes the whole file again, by `FileTools` and its retries on Windows.
    private static func append(_ lines: [String], _ library: URL) {
        let url = file(in: library)
        let read = try? String(contentsOf: url, encoding: .utf8)
        // A log that cannot be read is not overwritten.
        guard let sofar = read ?? (FileTools.exists(url) ? nil : "") else { return }
        let ended = sofar.isEmpty || sofar.hasSuffix("\n") ? sofar : sofar + "\n"
        try? FileTools.write(ended + lines.joined(), to: url)
    }

    private static func isFingerprint(_ field: String) -> Bool {
        field == "-" || (field.count == 16 && field.allSatisfy(\.isHexDigit))
    }
}
