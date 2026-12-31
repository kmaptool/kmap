import Foundation

enum PathResolution {
    static func nearestPresent(_ url: URL) -> URL {
        var head = url.standardizedFileURL
        while !FileTools.exists(head), head.pathComponents.count > 1 { head = head.deletingLastPathComponent() }
        return head
    }

    /// A folder not made yet resolves to its future path. On Windows also past `subst` and mapped
    /// drives.
    static func resolved(_ url: URL) -> String {
        let head = nearestPresent(url)
        let tail = Array(url.standardizedFileURL.pathComponents.dropFirst(head.pathComponents.count))
        #if os(Windows)
        // A file that does not open for a moment resolves by its folder, as a missing one.
        var folder = head, below = tail
        while true {
            if let final = Win32Path.final(of: folder.nativePath) {
                let trimmed = final.hasSuffix("\\") ? String(final.dropLast()) : final
                return ([trimmed] + below).joined(separator: "\\")
            }
            guard folder.pathComponents.count > 1 else { break }
            below.insert(folder.lastPathComponent, at: 0)
            folder = folder.deletingLastPathComponent()
        }
        #endif
        var resolved = FileTools.resolvingLinks(head)
        for part in tail { resolved.appendPathComponent(part) }
        return resolved.path
    }

    /// Case-folded where the volume ignores case, so that 2 spellings of a folder are equal.
    static func comparable(_ url: URL) -> String {
        let path = resolved(url)
        #if os(Linux)
        // A Windows drive under WSL ignores case, as Windows does.
        return Platform.current.isWSL && path.hasPrefix("/mnt/") ? path.lowercased() : path
        #elseif os(macOS)
        let volume = nearestPresent(url)
        let sensitive = (try? volume.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
            .volumeSupportsCaseSensitiveNames
        return sensitive == true ? path : path.lowercased()
        #else
        return path.lowercased()
        #endif
    }
}
