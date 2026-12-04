import Foundation

/// The rule sets on disk, shared by every kmap that runs: read and swapped under 1 lock.
struct SharedStyles {
    private static let abandonedAfter: TimeInterval = 86_400

    var directory = Paths.styles

    func locked<T>(_ body: () throws -> T) rethrows -> T {
        Paths.ensure(directory)
        return try FileLock.holding(directory.appendingPathComponent(".lock"), body)
    }

    func holds(_ folder: URL, marker: String) -> Bool {
        locked { Self.marker(of: folder) == marker && RuleFiles(directory: folder).missing.isEmpty }
    }

    /// Stamped before the swap, so the folder holds the old rules or the new.
    func install(_ build: URL, as folder: URL, marker: String) throws {
        let missing = RuleFiles(directory: build).missing
        guard missing.isEmpty else { throw StyleError.incomplete(missing: missing) }
        try FileTools.write(marker, to: build.appendingPathComponent(StyleFolders.marker))
        try locked {
            guard !StyleFolders.isRecovered(folder) || !FileTools.exists(folder) || StyleFolders.isKmaps(folder) else {
                throw StyleError.usersOwnFolder(Paths.display(folder))
            }
            try FileTools.replace(folder, with: build, aside: StyleFolders.swappedOut)
        }
    }

    /// For 1 build, as another can swap the rules while mkgmap reads them.
    /// - Returns: false where the copy has another marker.
    @discardableResult
    func snapshot(_ folder: URL, to copy: URL, expecting marker: String? = nil) throws -> Bool {
        try locked {
            FileTools.removeIfPresent(copy)
            do {
                // Not as a link, through which the build would edit the person's own files.
                try FileTools.copy(FileTools.resolvingLinks(folder), to: copy)
            } catch {
                // Half a copy would be compiled.
                FileTools.removeIfPresent(copy)
                throw error
            }
            return marker == nil || Self.marker(of: copy) == marker
        }
    }

    /// Temporary folders go after a day, as another kmap can be filling them.
    func removeAbandoned(now: Date = Date()) {
        let entries =
            (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        locked {
            for entry in entries {
                guard let original = StyleFolders.original(ofSwappedOut: entry) else { continue }
                if FileTools.exists(original) {
                    FileTools.removeIfPresent(entry)
                } else {
                    try? FileTools.move(entry, to: original)
                }
            }
        }
        for entry in entries where StyleFolders.isTemporary(entry.lastPathComponent) {
            guard let changed = FileTools.modified(of: entry), now.timeIntervalSince(changed) > Self.abandonedAfter
            else { continue }
            FileTools.removeIfPresent(entry)
        }
    }

    private static func marker(of folder: URL) -> String? {
        (try? String(contentsOf: folder.appendingPathComponent(StyleFolders.marker), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
