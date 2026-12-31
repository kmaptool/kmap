import Foundation

/// Free file names in the library.
enum TypNames {
    /// The start of a file name. Not empty, as a file named only by its extension is hidden.
    static func stem(of name: String) -> String {
        let slug = Slug.of(name)
        return slug.isEmpty ? "style" : slug
    }

    /// With a date where the plain name is taken, as a 2nd import is usually a newer version, and
    /// with a number for a 2nd in 1 day.
    static func dated(
        _ base: String,
        extension suffix: String,
        in directory: URL,
        on day: Date = Date()
    ) -> URL {
        guard isTaken(base, extension: suffix, in: directory) else {
            return directory.appendingPathComponent("\(base).\(suffix)")
        }
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd"
        // The same in every language of the computer.
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = TimeZone.current
        return free("\(base)-\(stamp.string(from: day))", extension: suffix, in: directory)
    }

    /// - Parameter own: a file that is about to get the name.
    static func free(
        _ base: String,
        extension suffix: String,
        in directory: URL,
        ignoring own: URL? = nil
    ) -> URL {
        var stem = base
        var counter = 2
        while isTaken(stem, extension: suffix, in: directory, ignoring: own) {
            stem = "\(base)-\(counter)"
            counter += 1
        }
        return directory.appendingPathComponent("\(stem).\(suffix)")
    }

    /// By the name without the extension, which is the id of a style: `.typ` and `.txt` of 1 name
    /// would be 1 style. `Foo Bar.typ` also takes its id, `foo-bar`.
    private static func isTaken(
        _ stem: String,
        extension suffix: String,
        in directory: URL,
        ignoring own: URL? = nil
    ) -> Bool {
        let kinds = ["typ", "txt"].contains(suffix.lowercased()) ? ["typ", "txt"] : [suffix]
        if kinds.contains(where: { FileTools.exists(directory.appendingPathComponent("\(stem).\($0)")) }) {
            return true
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let ids = names.filter { $0 != own?.lastPathComponent }.compactMap { name -> String? in
            let file = URL(fileURLWithPath: name)
            guard kinds.contains(file.pathExtension.lowercased()) else { return nil }
            return Slug.of(file.deletingPathExtension().lastPathComponent)
        }
        // Also the numbers that distinguish files of 1 id, as a profile may have them.
        let numbered = Dictionary(grouping: ids, by: { $0 }).flatMap { slug, files in
            files.count > 1 ? (2...files.count).map { "\(slug)-\($0)" } : []
        }
        let id = Slug.of(stem)
        return ids.contains(id) || numbered.contains(id)
    }
}
