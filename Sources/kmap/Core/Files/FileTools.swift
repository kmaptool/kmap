import Foundation

#if os(Windows)
import WinSDK
#endif

enum FileTools {
    /// Foundation's `linkItem` makes a symbolic link on Windows.
    static func hardLink(_ file: URL, at link: URL) -> Bool {
        #if os(Windows)
        file.nativePath.withCString(encodedAs: UTF16.self) { wideFile in
            link.nativePath.withCString(encodedAs: UTF16.self) { CreateHardLinkW($0, wideFile, nil) }
        }
        #else
        (try? FileManager.default.linkItem(at: file, to: link)) != nil
        #endif
    }

    /// Of what a link leads to, as a read gives it.
    static func size(of url: URL) -> Int64 { (attributes(of: url)?[.size] as? NSNumber)?.int64Value ?? 0 }

    /// Of what a link leads to.
    static func modified(of url: URL) -> Date? { attributes(of: url)?[.modificationDate] as? Date }

    private static func attributes(of url: URL) -> [FileAttributeKey: Any]? {
        func isLink(_ found: [FileAttributeKey: Any]?) -> Bool {
            found?[.type] as? FileAttributeType == .typeSymbolicLink
        }
        let own = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard isLink(own) else { return own }
        // A link to nothing leads to itself.
        let real = try? FileManager.default.attributesOfItem(atPath: resolvingLinks(url).path)
        return isLink(real) ? nil : real
    }

    /// For a folder, the sum of its files: a BaseCamp map is a folder.
    static func treeSize(of url: URL) -> Int64 {
        guard isDirectory(url) else { return size(of: url) }
        return treeSize(of: url) { _ in true }
    }

    /// What removing a folder frees: not the files that have another name elsewhere.
    static func sizeFreed(byRemoving folder: URL) -> Int64 {
        treeSize(of: folder) { ($0[.referenceCount] as? NSNumber)?.intValue ?? 1 < 2 }
    }

    private static func treeSize(of url: URL, where isCounted: ([FileAttributeKey: Any]) -> Bool) -> Int64 {
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) else { return 0 }
        var total: Int64 = 0
        // 1 call per item; a link is counted as itself.
        for case let item as URL in walker {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: item.path),
                attrs[.type] as? FileAttributeType != .typeDirectory, isCounted(attrs),
                let bytes = attrs[.size] as? NSNumber
            else { continue }
            total += bytes.int64Value
        }
        return total
    }

    /// Links are not followed. URL resource values trap on Windows on a file of 2 to 4 GB.
    static func type(of url: URL) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
    }

    /// Links are not followed. A directory walk has the resource values already, but on Windows
    /// they trap on a file of 2 to 4 GB.
    static func isRegularFile(_ url: URL) -> Bool {
        #if os(Windows)
        type(of: url) == .typeRegular
        #else
        (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        #endif
    }

    static func isDirectoryItself(_ url: URL) -> Bool {
        #if os(Windows)
        type(of: url) == .typeDirectory
        #else
        var held = stat()
        return lstat(url.path, &held) == 0 && held.st_mode & S_IFMT == S_IFDIR
        #endif
    }

    /// No link, junction or mount.
    static func isPlainFolder(_ entry: URL, in folder: URL) -> Bool {
        isDirectoryItself(entry)
            && resolvingLinks(entry).path == resolvingLinks(folder).appendingPathComponent(entry.lastPathComponent).path
            && sameVolume(entry, folder)
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Whether the name is taken, also by a link to nothing.
    static func isTaken(_ url: URL) -> Bool {
        #if os(Windows)
        url.nativePath.withCString(encodedAs: UTF16.self) { GetFileAttributesW($0) } != INVALID_FILE_ATTRIBUTES
        #else
        var held = stat()
        return lstat(url.path, &held) == 0
        #endif
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// On Windows `isExecutableFile` goes by the extension and accepts missing paths, and
    /// `fileExists` rejects app execution aliases, which are reparse points. `Platform.which` adds
    /// the extension.
    static func isExecutable(_ path: String) -> Bool {
        #if os(Windows)
        let attributes = path.withCString(encodedAs: UTF16.self) { GetFileAttributesW($0) }
        guard attributes != INVALID_FILE_ATTRIBUTES else { return false }
        return attributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) == 0
        #else
        return FileManager.default.isExecutableFile(atPath: path)
        #endif
    }

    /// Hidden files count. False where the folder cannot be read.
    static func isEmptyFolder(_ url: URL) -> Bool {
        isDirectoryItself(url) && (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.isEmpty == true
    }

    /// All there is in a folder, or in the one that a link leads to, by the path given. On macOS a
    /// link cannot be listed by its URL.
    static func entries(
        of folder: URL,
        keys: [URLResourceKey]? = nil,
        options: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        let real = resolvingLinks(folder)
        let found = try FileManager.default.contentsOfDirectory(
            at: real,
            includingPropertiesForKeys: keys,
            options: options
        )
        return real == folder
            ? found
            : found.map {
                folder.appendingPathComponent($0.lastPathComponent, isDirectory: $0.hasDirectoryPath)
            }
    }

    /// Sorted by name, not recursive.
    static func contents(of dir: URL, extension ext: String? = nil) -> [URL] {
        let items = (try? entries(of: dir, options: .skipsHiddenFiles)) ?? []
        let filtered =
            ext.map { e in
                items.filter { $0.pathExtension.lowercased() == e.lowercased() }
            } ?? items
        return filtered.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Sorted by name. For archives of unknown layout.
    static func allFiles(under dir: URL, extension ext: String? = nil, hidden: Bool = false) -> [URL] {
        guard
            let walker = FileManager.default.enumerator(
                at: dir,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: hidden ? [] : [.skipsHiddenFiles]
            )
        else { return [] }
        var out: [URL] = []
        for case let url as URL in walker {
            guard isRegularFile(url) else { continue }
            if let ext, url.pathExtension.lowercased() != ext.lowercased() { continue }
            out.append(url)
        }
        return out.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// `url` itself where it does not open. On Windows Foundation turns `\\?\UNC\server\share` into
    /// a relative path and traps on a volume without a drive letter.
    static func resolvingLinks(_ url: URL) -> URL {
        #if os(Windows)
        guard var final = Win32File.finalPath(of: url.nativePath) else { return url }
        if final.hasPrefix(#"\\?\UNC\"#) {
            final = #"\\"# + final.dropFirst(8)
        } else if final.hasPrefix(#"\\?\"#) {
            final = String(final.dropFirst(4))
        }
        return URL(fileURLWithPath: final)
        #else
        return url.resolvingSymlinksInPath()
        #endif
    }

    /// Links to folders are followed: a cache may be on another disk. The paths go through the
    /// link. A file with 2 paths is listed once, by the nearer.
    static func filesThroughLinks(under dir: URL, extension ext: String) -> [URL] {
        // Real path to the first path found.
        var found: [String: String] = [:]
        var walked = Set<String>()
        // Folders behind links wait until the folder that holds the link is walked.
        var waiting = [dir]
        while !waiting.isEmpty {
            let shown = waiting.removeFirst()
            let real = resolvingLinks(shown)
            guard walked.insert(real.path).inserted, let walker = FileManager.default.enumerator(atPath: real.path)
            else { continue }
            for case let entry as String in walker {
                let parts = entry.split { $0 == "/" || $0 == "\\" }.map(String.init)
                // Hidden files are skipped, as in the other walks.
                if parts.contains(where: { $0.hasPrefix(".") }) { continue }
                let reached = parts.reduce(shown) { $0.appendingPathComponent($1) }
                if reached.pathExtension.lowercased() == ext.lowercased() {
                    let key = resolvingLinks(reached).path
                    if found[key] == nil { found[key] = reached.path }
                } else if type(of: reached) == .typeSymbolicLink, isDirectory(reached) {
                    waiting.append(reached)
                }
            }
        }
        return found.values.sorted().map { URL(fileURLWithPath: $0) }
    }

    static func volume(of url: URL) -> String? {
        #if canImport(Darwin)
        guard let id = (try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
        else { return nil }
        return id.description
        #elseif os(Windows)
        return Win32File.volume(of: url.nativePath)
        #else
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        return "\(info.st_dev)"
        #endif
    }

    /// Whether names that differ only in case are 1 file.
    static func foldsCase(in folder: URL) -> Bool {
        #if os(Windows)
        return true
        #elseif canImport(Darwin)
        let values = try? folder.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
        return values?.volumeSupportsCaseSensitiveNames == false
        #else
        return false
        #endif
    }

    static func isOutOfSpace(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain, ns.code == CocoaError.fileWriteOutOfSpace.rawValue { return true }
        #if os(Windows)
        if let failure = error as? Win32FileFailure,
            failure.code == DWORD(ERROR_DISK_FULL) || failure.code == DWORD(ERROR_HANDLE_DISK_FULL)
        {
            return true
        }
        // A Windows code wrapped by Foundation, under any domain. The domain of a Swift error has a
        // dot, and its code is the number of a case.
        if ns.domain != NSCocoaErrorDomain, ns.domain != NSPOSIXErrorDomain, !ns.domain.contains("."),
            ns.code == Int(ERROR_DISK_FULL) || ns.code == Int(ERROR_HANDLE_DISK_FULL)
        {
            return true
        }
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(ENOSPC) { return true }
        #else
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(ENOSPC) || ns.code == Int(EDQUOT) { return true }
        #endif
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isOutOfSpace(underlying) }
        return false
    }

    /// Nil where unknown. On Darwin with the purgeable space, which some volumes give as 0.
    static func freeSpaceBytes(at url: URL) -> Int64? {
        #if canImport(Darwin)
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
            let capacity = values.volumeAvailableCapacityForImportantUsage, capacity > 0
        {
            return capacity
        }
        #endif
        return (try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity.map(
            Int64.init
        )
    }

    /// Lowercased; anything but letters, digits, `-` and `_` becomes a hyphen.
    static func slugify(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = s.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        return String(mapped)
            .replacingOccurrences(of: "--", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            .lowercased()
    }
}
