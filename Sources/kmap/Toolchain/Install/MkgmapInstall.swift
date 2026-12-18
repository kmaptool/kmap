import Foundation

struct MkgmapInstall: InstallStep {
    let context: InstallContext
    var release = MkgmapRelease.download

    var replaces: URL? { MkgmapRelease.folder }

    func run() async throws {
        // The unpacker is checked before the download.
        try context.unpacker()
        let zip = Paths.tools.appendingPathComponent(release.file)
        try await fetch(to: zip)
        defer { FileTools.removeIfPresent(zip) }
        let staging = Paths.tools.appendingPathComponent("\(StagingSweep.mkgmap)\(UUID().uuidString.prefix(8))")
        Paths.ensure(staging)
        defer { FileTools.removeIfPresent(staging) }

        try install(try await unpack(zip, into: staging))
        log.ok("installed \(MkgmapRelease.jarName) → \(Paths.display(MkgmapRelease.folder))")
        // Recorded for the earlier jar.
        WarmStartFiles.forgetAll(for: MkgmapRelease.jar)
    }

    private func fetch(to zip: URL) async throws {
        log.append("using \(release.file)")
        Paths.ensure(Paths.tools)
        let downloader = Downloader(log: log)
        progress?.downloading(t("downloading %@", release.file), downloader.progress)
        try await downloader.download(url: release.url, to: zip, connections: Downloader.connections)
        do {
            try release.verify(zip)
        } catch {
            FileTools.removeIfPresent(zip)
            throw error
        }
        log.ok("downloaded \(Fmt.bytes(FileTools.size(of: zip))), checksum verified")
    }

    private func unpack(_ zip: URL, into staging: URL) async throws -> URL {
        progress?.step(t("unpacking"))
        try await context.unpack(zip, into: staging)
        let jars = FileTools.allFiles(under: staging, extension: "jar")
        guard let jar = jars.first(where: { $0.lastPathComponent == MkgmapRelease.jarName }) else {
            throw InstallError("\(MkgmapRelease.jarName) was not inside \(zip.lastPathComponent)")
        }
        return jar
    }

    /// Whole: `--version` works for a jar without its libraries too.
    private func install(_ jar: URL) throws {
        let fresh = Paths.tools.appendingPathComponent(StagingSweep.freshMkgmap, isDirectory: true)
        FileTools.removeIfPresent(fresh)
        Paths.ensure(fresh)
        do {
            try FileTools.copy(jar, to: fresh.appendingPathComponent(MkgmapRelease.jarName))
            let libraries = MkgmapJar.libraries(beside: jar)
            if FileTools.exists(libraries) {
                try FileTools.copy(libraries, to: fresh.appendingPathComponent(libraries.lastPathComponent))
            }
            // The patched jar stays, and the source it is built from.
            for name in [MkgmapPatch.jarName] + MkgmapRelease.sources.values.map(\.file) {
                let kept = MkgmapRelease.folder.appendingPathComponent(name)
                if FileTools.exists(kept) { try FileTools.copy(kept, to: fresh.appendingPathComponent(name)) }
            }
            try place([(MkgmapRelease.folder, fresh)])
        } catch {
            FileTools.removeIfPresent(fresh)
            throw error
        }
    }
}
