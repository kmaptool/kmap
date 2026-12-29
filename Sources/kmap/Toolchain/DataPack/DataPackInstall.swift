import Foundation

struct DataPackInstall: InstallStep {
    let context: InstallContext
    let pack: DataPack

    private var name: String {
        pack.id == .sea ? t("precompiled coastline polygons (~344 MB)") : t("administrative boundaries (~2.5 GB)")
    }

    func run() async throws {
        log.step("downloading \(name)")
        Folders.ensure(Paths.tools)
        let downloader = Downloader(log: log)
        progress?.downloading(t("downloading %@", name), downloader.progress)
        // As in a build: a download resumes only with the same number.
        let connections = toolchain.settings.settings.downloadConnections
        try await DataPackFetch(pack: pack, downloader: downloader, connections: connections).run()
        log.ok("\(pack.file.lastPathComponent) ready — \(Fmt.bytes(FileTools.size(of: pack.target)))")
    }
}
