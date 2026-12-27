import Foundation

struct MkgmapInstall: InstallStep {
    let context: InstallContext
    var release = MkgmapRelease.download

    var replaces: URL? { MkgmapRelease.folder }

    func run() async throws {
        // The unpacker is checked before the download.
        try context.unpacker()
        let zip = StagingSweep.archive(release.file, for: .mkgmap)
        try await fetch(to: zip)
        defer { FileTools.removeIfPresent(zip) }
        let staging = StagingSweep.folder(StagingSweep.mkgmap)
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
            throw InstallError("\(MkgmapRelease.jarName) was not inside \(release.file)")
        }
        return jar
    }

    /// The jar after its libraries, as `--version` works without them too. The rest of the folder stays,
    /// as the patched jar and a person's own files.
    private func install(_ jar: URL) throws {
        let folder = MkgmapRelease.folder, libraries = MkgmapJar.libraries(beside: jar)
        Paths.ensure(folder)
        var pairs = [(destination: MkgmapRelease.jar, fresh: jar)]
        if FileTools.exists(libraries) {
            pairs.insert((MkgmapJar.libraries(beside: MkgmapRelease.jar), libraries), at: 0)
        }
        try place(pairs)
        for entry in (try? FileTools.entries(of: folder)) ?? []
        where MkgmapRelease.isOldSource(entry.lastPathComponent) { FileTools.removeIfPresent(entry) }
    }
}
