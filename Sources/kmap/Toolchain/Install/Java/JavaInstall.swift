import Foundation

/// A JDK in kmap's own folder: by request, or where the package manager gives none.
struct JavaInstall: InstallStep {
    let context: InstallContext
    var features = AdoptiumCatalog.features
    var latest: @Sendable (_ feature: Int) async throws -> JavaRelease = {
        try await AdoptiumCatalog.latest($0)
    }

    var replaces: URL? { OwnJava.home }

    func run() async throws {
        guard AdoptiumCatalog.isAvailable() else { throw JavaInstallError.unsupportedMachine }
        let held = try InstallLock.java.hold()
        defer { withExtendedLifetime(held) {} }
        for (feature, older) in zip(features, features.dropFirst().map(Optional.some) + [nil]) {
            do {
                return try await install(feature)
            } catch {
                // A stop comes as an error of whatever was under way.
                if error.isStop || Task.isCancelled { throw CancellationError() }
                guard let older, JavaInstallError.allowsOlder(error, than: feature) else { throw error }
                log.append("Java \(feature): \(ErrorWords.of(error)) — Java \(older) instead")
            }
        }
    }

    private func install(_ feature: Int) async throws {
        begin(t("looking up the current Java %d build", feature))
        let release = try await latest(feature)
        log.append(t("%1$@ — %2$@", release.name, Fmt.bytes(Int64(release.bytes))))

        let format: ArchiveFormat = release.fileName.hasSuffix(".zip") ? .zip : .tarGzip
        try context.unpacker(format)
        let archive = Paths.tools.appendingPathComponent(release.fileName)
        defer { FileTools.removeIfPresent(archive) }
        try await fetch(release, to: archive)

        let staging = Paths.tools.appendingPathComponent("\(StagingSweep.java)\(UUID().uuidString.prefix(8))")
        Paths.ensure(staging)
        defer { FileTools.removeIfPresent(staging) }
        begin(t("unpacking"))
        try await context.unpack(archive, into: staging, format: format)
        // A build for a newer system unpacks and does not start.
        guard let unpacked = OwnJava.java(under: staging), JavaProbe.runtime(at: unpacked.path) != nil else {
            throw JavaInstallError.doesNotRun
        }
        try place([(OwnJava.home, staging)])
        toolchain.invalidate()
        guard let own = OwnJava.installed(), let java = JavaProbe.runtime(at: own.path) else {
            throw JavaInstallError.doesNotRun
        }
        log.ok(t("Java ready — %@", java.version))
        noteJavaInUse(besides: java)
    }

    private func fetch(_ release: JavaRelease, to archive: URL) async throws {
        Paths.ensure(Paths.tools)
        let downloader = Downloader(log: log)
        progress?.downloading(t("downloading %@", release.name), downloader.progress)
        try await downloader.download(url: release.link, to: archive, connections: Downloader.connections)
        begin(t("checking the download"))
        let digest = SHA256.hex(ofFileAt: archive) ?? ""
        guard digest == release.checksum else {
            throw JavaInstallError.badChecksum(expected: release.checksum, got: digest)
        }
    }

    /// See `JavaSearch.preferred`.
    private func noteJavaInUse(besides own: JavaRuntime) {
        guard let used = toolchain.findJava(), used.path != own.path else { return }
        let isNamed = toolchain.javaSearch.named.contains(used.path)
        log.append(
            t(
                isNamed ? "builds go on with %1$@, which you named" : "builds go on with %1$@, which is as new",
                "\(used.path) (\(used.version))"
            )
        )
    }
}
