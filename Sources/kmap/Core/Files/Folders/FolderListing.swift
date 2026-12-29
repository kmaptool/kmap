import Foundation

enum FolderListing {
    /// The content of a folder, or of the target of a link, by the path given. macOS does not list
    /// a link by its URL.
    static func entries(
        of folder: URL,
        keys: [URLResourceKey]? = nil,
        options: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        let real = FileTools.resolvingLinks(folder)
        let found = try FileManager.default.contentsOfDirectory(
            at: real,
            includingPropertiesForKeys: keys,
            options: options
        )
        guard real != folder else { return found }
        return found.map {
            folder.appendingPathComponent($0.lastPathComponent, isDirectory: $0.hasDirectoryPath)
        }
    }

    /// Without hidden ones, sorted by name, not recursive.
    static func contents(of folder: URL, extension ext: String? = nil) -> [URL] {
        ((try? entries(of: folder, options: .skipsHiddenFiles)) ?? [])
            .filter { has(ext, $0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The files in a folder and those below, sorted by name.
    static func allFiles(under folder: URL, extension ext: String? = nil, hidden: Bool = false) -> [URL] {
        guard
            let walker = FileManager.default.enumerator(
                at: folder,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: hidden ? [] : [.skipsHiddenFiles]
            )
        else { return [] }
        var out: [URL] = []
        for case let url as URL in walker where FileTools.isRegularFile(url) && has(ext, url) { out.append(url) }
        return out.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Links to folders are followed, as a cache may be on another disk. The paths go through the
    /// link. A file with 2 paths is listed once, by the nearer.
    static func filesThroughLinks(under folder: URL, extension ext: String) -> [URL] {
        // Real path to the first path found.
        var found: [String: String] = [:]
        var walked = Set<String>()
        // Folders behind links wait until the folder that holds the link is walked.
        var waiting = [folder]
        while !waiting.isEmpty {
            let shown = waiting.removeFirst()
            let real = FileTools.resolvingLinks(shown)
            guard walked.insert(real.path).inserted, let walker = FileManager.default.enumerator(atPath: real.path)
            else { continue }
            for case let entry as String in walker {
                let parts = entry.split { $0 == "/" || $0 == "\\" }.map(String.init)
                if parts.contains(where: { $0.hasPrefix(".") }) { continue }
                let reached = parts.reduce(shown) { $0.appendingPathComponent($1) }
                if has(ext, reached) {
                    let key = FileTools.resolvingLinks(reached).path
                    if found[key] == nil { found[key] = reached.path }
                } else if FileTools.type(of: reached) == .typeSymbolicLink, FileTools.isDirectory(reached) {
                    waiting.append(reached)
                }
            }
        }
        return found.values.sorted().map { URL(fileURLWithPath: $0) }
    }

    /// In any case of letters. True for a nil extension.
    private static func has(_ ext: String?, _ url: URL) -> Bool {
        ext.map { url.pathExtension.lowercased() == $0.lowercased() } ?? true
    }
}
