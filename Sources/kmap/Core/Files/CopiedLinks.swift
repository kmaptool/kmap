import Foundation

enum CopiedLinks {
    /// Makes a relative link absolute where it would lead elsewhere from the copy. One to a place
    /// inside the folder is left.
    static func keepTargets(in copy: URL, copiedFrom source: URL) throws {
        guard FileTools.isDirectoryItself(copy), let paths = FileManager.default.enumerator(atPath: copy.path)
        else { return }
        for case let path as String in paths {
            let link = copy.appendingPathComponent(path)
            guard FileTools.type(of: link) == .typeSymbolicLink,
                try !FileManager.default.destinationOfSymbolicLink(atPath: link.path).hasPrefix("/")
            else { continue }
            let target = FileTools.resolvingLinks(source.appendingPathComponent(path))
            guard FileTools.exists(target) else { continue }
            if let place = place(of: target, in: source),
                place == self.place(of: FileTools.resolvingLinks(link), in: copy)
            {
                continue
            }
            try inWritable(link.deletingLastPathComponent()) {
                try FileTools.remove(link)
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
            }
        }
    }

    /// The path inside the folder, nil for a place outside.
    private static func place(of url: URL, in folder: URL) -> [String]? {
        let parts = url.pathComponents, root = FileTools.resolvingLinks(folder).pathComponents
        return parts.starts(with: root) ? Array(parts.dropFirst(root.count)) : nil
    }

    /// A copy of a read-only folder is read-only too, so it is opened for the change.
    private static func inWritable(_ folder: URL, _ body: () throws -> Void) throws {
        let rights = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
        guard let rights, rights & 0o200 == 0 else { return try body() }
        func set(_ rights: Int) throws {
            try FileManager.default.setAttributes([.posixPermissions: rights], ofItemAtPath: folder.path)
        }
        try set(rights | 0o200)
        defer { try? set(rights) }
        try body()
    }
}
