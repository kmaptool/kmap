import Foundation

enum PathResolution {
    static func nearestPresent(_ url: URL) -> URL {
        var head = url.standardizedFileURL
        while !FileTools.exists(head), head.pathComponents.count > 1 { head = head.deletingLastPathComponent() }
        return head
    }

    /// A folder not made yet reads as it will once made. On Windows also past `subst` and mapped
    /// drives.
    static func resolved(_ url: URL) -> String {
        let head = nearestPresent(url)
        let tail = Array(url.standardizedFileURL.pathComponents.dropFirst(head.pathComponents.count))
        #if os(Windows)
        if let final = Win32File.finalPath(of: head.nativePath) {
            let trimmed = final.hasSuffix("\\") ? String(final.dropLast()) : final
            return ([trimmed] + tail).joined(separator: "\\")
        }
        #endif
        var resolved = FileTools.resolvingLinks(head)
        for part in tail { resolved.appendPathComponent(part) }
        return resolved.path
    }

    /// Case-folded where the volume ignores case, so 2 spellings of 1 folder compare equal.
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
