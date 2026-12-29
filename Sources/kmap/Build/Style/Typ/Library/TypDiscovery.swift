import Foundation

/// Finds TYPs to take in the Garmin folders of home and of every mounted volume.
enum TypDiscovery {
    /// In folders, from a root.
    private static let deepest = 3
    private static let mostFiles = 400

    /// Nowhere in a test run, as `Paths.root` keeps it off the real settings.
    static var defaultRoots: [URL] { TestRun.isOn ? [] : roots() }

    static func roots(volumes: [URL] = RemovableMedia.volumes()) -> [URL] {
        ([Paths.home] + volumes).map { $0.appendingPathComponent("Garmin", isDirectory: true) }
            .filter { FileTools.exists($0) }
    }

    /// Blocking and slow, as every Garmin folder on every volume is read.
    /// - Parameter excluding: the output folder of kmap.
    static func discover(in roots: [URL] = defaultRoots, excluding output: URL?) -> [TypCandidate] {
        let outputPath = output.map { $0.standardizedFileURL.path + "/" }
        var found: [TypCandidate] = []
        var seenProducts = Set<String>()
        for url in roots.lazy.flatMap({ files(under: $0, excludingPrefix: outputPath) }) {
            if Task.isCancelled { return [] }
            if let candidate = candidate(at: url, seenProducts: &seenProducts) { found.append(candidate) }
        }
        return found.sorted { ($0.name.lowercased(), $0.familyID) < ($1.name.lowercased(), $1.familyID) }
    }

    private static func candidate(at url: URL, seenProducts: inout Set<String>) -> TypCandidate? {
        let folder = url.deletingLastPathComponent().lastPathComponent
        if url.pathExtension.lowercased() == "typ" {
            guard let info = TypInfo.read(url) else { return nil }
            return TypCandidate(
                url: url,
                isEmbedded: false,
                familyID: info.familyID,
                productID: info.productID,
                size: FileTools.size(of: url),
                name: url.deletingPathExtension().lastPathComponent,
                location: folder,
                fingerprint: TypFingerprint.of(url)
            )
        }
        // 1 per product, as every tile of a map may have the same TYP. The fingerprint comes after,
        // as it reads the whole file.
        guard let identity = ImgTyp.identity(in: url),
            seenProducts.insert("\(identity.familyID)-\(identity.productID)-\(identity.size)").inserted
        else { return nil }
        return TypCandidate(
            url: url,
            isEmbedded: true,
            familyID: identity.familyID,
            productID: identity.productID,
            size: Int64(identity.size),
            name: folder,
            location: url.lastPathComponent,
            fingerprint: TypFingerprint.of(url)
        )
    }

    /// Not by the enumerator of Foundation: on Windows its `skipDescendants` skips every later
    /// folder too.
    private static func files(under root: URL, excludingPrefix output: String?) -> [URL] {
        var out: [URL] = []
        func walk(_ folder: URL, depth: Int) {
            let entries = try? FolderListing.entries(
                of: folder,
                keys: [.isDirectoryKey, .isPackageKey],
                options: .skipsHiddenFiles
            )
            for url in entries ?? [] {
                if out.count > mostFiles { return }
                if let output, url.standardizedFileURL.path.hasPrefix(output) { continue }
                if FileTools.isDirectoryItself(url) {
                    if depth < deepest, !isSkipped(url) { walk(url, depth: depth + 1) }
                } else if ["typ", "img"].contains(url.pathExtension.lowercased()) {
                    out.append(url)
                }
            }
        }
        walk(root, depth: 1)
        return out
    }

    /// A `.gmap` has hundreds of tiles, with its TYP beside it. A map of kmap has a build-info.txt
    /// beside it.
    private static func isSkipped(_ folder: URL) -> Bool {
        folder.pathExtension.lowercased() == "gmap" || isPackage(folder)
            || FileTools.exists(folder.appendingPathComponent("build-info.txt"))
    }

    /// A folder that macOS shows as a file.
    private static func isPackage(_ url: URL) -> Bool {
        #if canImport(Darwin)
        (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true
        #else
        false
        #endif
    }
}
