import Foundation

/// Viewfinder Panoramas tiles, in archives of a zone each. Only the image map of the coverage page
/// tells which holds a degree, so a fetch corrects the index (pyhgtmap's) to what an archive held.
enum ViewfinderDEM {
    private static let connections = 4

    static func sourceID(_ resolution: Int) -> String { "view\(resolution)" }

    static func directoryName(_ resolution: Int) -> String { "VIEW\(resolution)" }

    static func cacheDirectory(_ resolution: Int) -> URL {
        Paths.hgtCache.appendingPathComponent(directoryName(resolution), isDirectory: true)
    }

    static func cachedTile(_ area: String, resolution: Int) -> URL {
        cacheDirectory(resolution).appendingPathComponent("\(area).hgt")
    }

    /// The size alone says whether a `.hgt` is whole.
    static func expectedSize(_ resolution: Int) -> Int64 {
        let n = Int64(HGTConversion.arcSecondsPerDegree / resolution + 1)
        return 2 * n * n
    }

    static func isComplete(_ url: URL, resolution: Int) -> Bool {
        FileTools.exists(url) && FileTools.size(of: url) == expectedSize(resolution)
    }

    /// Keeps the archive's other tiles, usually the neighbours asked for next.
    @discardableResult
    static func fetch(
        _ area: String,
        resolution: Int,
        index: inout Index,
        downloader: Downloader,
        runner: ProcessRunner,
        log: @escaping (String) -> Void
    ) async throws -> URL {
        let destination = cachedTile(area, resolution: resolution)
        if isComplete(destination, resolution: resolution) { return destination }

        let directory = cacheDirectory(resolution)
        Paths.ensure(directory)
        SweptOnce.sweep(directory) { removeAbandonedStaging(in: $0) }
        let candidates = index.urls(for: area)
        guard !candidates.isEmpty else { throw ViewfinderTrouble.notCovered(area) }

        var trouble: Error?
        for zip in candidates {
            guard let url = URL(string: zip), url.scheme == "http" || url.scheme == "https" else { continue }
            let archive = directory.appendingPathComponent("download-\(UUID().uuidString.prefix(8)).zip")
            defer {
                FileTools.removeIfPresent(archive)
                PartFiles(destination: archive).removeParts()
                FileTools.removeIfPresent(PartFiles(destination: archive).layout)
            }
            do {
                log("fetching \(url.lastPathComponent) for \(area)")
                _ = try await downloader.download(url: url, to: archive, connections: connections, lockHeld: true)
                let (names, whole, code) = try await unpack(
                    archive,
                    into: directory,
                    resolution: resolution,
                    runner: runner
                )
                // Not sea.
                if !whole { trouble = ViewfinderTrouble.unpackedInPart(url.lastPathComponent, code) }
                let unpacked = names.sorted()
                // A zone by the sea holds fewer tiles than its rectangle. An unpack that stopped
                // says nothing.
                if whole, !unpacked.isEmpty, index.entries[zip]?.sorted() != unpacked {
                    index.entries[zip] = unpacked
                    try? index.save(to: indexFile(resolution), resolution: resolution)
                }
            } catch {
                if error is CancellationError || Task.isCancelled || downloader.wasCancelled { throw error }
                log("\(url.lastPathComponent): \(ErrorWords.of(error))")
                trouble = error
                continue
            }
            if isComplete(destination, resolution: resolution) { return destination }
        }
        if let trouble { throw ViewfinderTrouble.unreachable(area, ErrorWords.of(trouble)) }
        throw ViewfinderTrouble.notInAnyArchive(area)
    }

    /// Left by a killed fetch. Under an hour old, it may be another kmap's.
    static func removeAbandonedStaging(in directory: URL, now: Date = Date()) {
        let entries =
            (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        // A long download finishes some parts well before others.
        func archive(_ name: String) -> String {
            guard name.hasPrefix("download-"), let zip = name.range(of: ".zip") else { return name }
            return String(name[..<zip.upperBound])
        }
        let staging = entries.filter { isOwnStaging($0, in: directory) }
        var newest: [String: Date] = [:]
        for entry in staging {
            let key = archive(entry.lastPathComponent)
            let changed = FileTools.modified(of: entry) ?? now
            newest[key] = max(newest[key] ?? .distantPast, changed)
        }
        for entry in staging {
            guard let changed = newest[archive(entry.lastPathComponent)], now.timeIntervalSince(changed) > 3600 else {
                continue
            }
            FileTools.removeIfPresent(entry)
        }
    }

    static func isOwnStagingName(_ name: String) -> Bool {
        guard isStaging(name) else { return false }
        guard let zip = name.range(of: ".zip") else { return true }
        return PartFiles.isDownloadTail(name[zip.upperBound...])
    }

    static func isOwnStaging(_ entry: URL, in directory: URL) -> Bool {
        let name = entry.lastPathComponent
        guard isOwnStagingName(name) else { return false }
        return name.hasPrefix("unpack-")
            ? FileTools.isPlainFolder(entry, in: directory) : FileTools.isRegularFile(entry)
    }

    static func isStaging(_ name: String) -> Bool {
        // A folder of the user's on the way to the cache may be `unpack-2026`.
        func mark(_ text: Substring) -> Bool { text.count == 8 && text.allSatisfy { $0.isASCII && $0.isHexDigit } }
        if name.hasPrefix("unpack-") { return mark(name.dropFirst("unpack-".count)) }
        guard name.hasPrefix("download-"), let zip = name.range(of: ".zip") else { return false }
        return mark(name[name.index(name.startIndex, offsetBy: "download-".count)..<zip.lowerBound])
    }

    /// From a stopped unpack, only full-size tiles, never over a cached one.
    static func land(_ staging: URL, into directory: URL, whole: Bool, resolution: Int) -> [String] {
        var names: [String] = []
        for file in FileTools.allFiles(under: staging) where file.pathExtension.lowercased() == "hgt" {
            if !whole && !isComplete(file, resolution: resolution) { continue }
            let name = file.deletingPathExtension().lastPathComponent.uppercased()
            let landing = directory.appendingPathComponent("\(name).hgt")
            // Full length, yet maybe the member whose check failed.
            if !whole, FileTools.exists(landing) { continue }
            FileTools.removeIfPresent(landing)
            try? FileTools.move(file, to: landing)
            names.append(name)
        }
        return names
    }

    private static func unpack(
        _ archive: URL,
        into directory: URL,
        resolution: Int,
        runner: ProcessRunner
    ) async throws -> (names: [String], whole: Bool, code: Int32) {
        let staging = directory.appendingPathComponent("unpack-\(UUID().uuidString.prefix(8))")
        Paths.ensure(staging)
        defer { FileTools.removeIfPresent(staging) }
        guard let unpacker = Archive.current else {
            throw ViewfinderTrouble.cannotUnpack(Archive.missingNote())
        }
        let unpack = unpacker.unpack(archive, into: staging)
        let ran = try await runner.run(unpack.executable, unpack.arguments, allowFailure: true) { _ in }
        // unzip says 1 for a warning, with everything unpacked.
        let whole = ran.exitCode == 0 || (unpacker.tool == .unzip && ran.exitCode == 1)
        return (land(staging, into: directory, whole: whole, resolution: resolution), whole, ran.exitCode)
    }
}
