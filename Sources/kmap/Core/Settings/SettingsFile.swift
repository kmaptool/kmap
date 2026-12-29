import Foundation

/// A reading changes nothing on the disk.
enum SettingsFile {
    /// Keeps other runs out.
    static func locked<T>(_ body: () throws -> T) rethrows -> T {
        try FileLock.holding(Paths.settingsFile.appendingPathExtension("lock"), body)
    }

    static func opened() -> SettingsReading {
        switch read() {
        // Another run may have been replacing it.
        case .damaged, .unopened: return locked(read)
        case let found: return found
        }
    }

    static func read() -> SettingsReading {
        let data: Data
        do {
            data = try Data(contentsOf: Paths.settingsFile)
        } catch {
            return FileTools.isTaken(Paths.settingsFile) ? .unopened(error) : .absent
        }
        guard let found = SettingsDecoder.decode(data) else { return .damaged(nil, data) }
        return found.isWhole ? .whole(found.settings, data) : .damaged((found.settings, found.content), data)
    }

    /// The only place that writes the file, called under `locked`. A file that cannot be opened is
    /// not replaced, and a damaged one only after its content is kept beside it. A link stays a
    /// link.
    /// - Parameter found: the current file.
    /// - Returns: the copy of a damaged file.
    static func replace(_ found: SettingsReading, with settings: Settings) throws -> URL? {
        var copy: URL?
        switch found {
        case .absent, .whole: break
        case .damaged(_, let data): copy = try keep(data)
        case .unopened(let error): throw error
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var content = try encoder.encode(settings)
        if let read = found.settings, let file = found.content {
            content = try UnknownFields.carried(from: file, read: encoder.encode(read), into: content) ?? content
        }
        try FileTools.write(content, to: FileTools.resolvingLinks(Paths.settingsFile))
        return copy
    }

    static func notOpened(_ error: Error) -> String {
        let target = try? FileManager.default.destinationOfSymbolicLink(atPath: Paths.settingsFile.path)
        let link = target.map { ", a link to \($0)," } ?? ""
        return "the settings file\(link) cannot be read: \(ErrorWords.of(error))"
    }

    /// Under the first name that is free, or already holds the same.
    private static func keep(_ damaged: Data) throws -> URL {
        let folder = Paths.settingsFile.deletingLastPathComponent()
        var copy = folder.appendingPathComponent("settings.unreadable.json"), number = 1
        while FileTools.isTaken(copy) {
            if (try? Data(contentsOf: copy)) == damaged { return copy }
            number += 1
            copy = folder.appendingPathComponent("settings.unreadable-\(number).json")
        }
        try FileTools.write(damaged, to: copy)
        return copy
    }
}
