import Foundation

struct ToolInstall {
    let context: InstallContext

    init(toolchain: Toolchain, log: Log, runner: ProcessRunner, progress: InstallProgress? = nil) {
        context = InstallContext(toolchain: toolchain, log: log, runner: runner, progress: progress)
    }

    /// - Parameter downloading: kmap's own JDK even where the package manager has one.
    func run(_ id: ToolID, downloading: Bool = false) async throws {
        defer {
            context.toolchain.invalidate()
            context.progress?.finish()
        }
        StagingSweep.run()
        let step = step(for: id, downloading: downloading)
        // Before the download, not after it.
        if let replaced = step.replaces, FileTools.exists(replaced) { try ToolSwap.refuseWhileBuilding() }
        let held = id == .mkgmap || id == .patch ? try InstallLock.mkgmap.hold() : nil
        defer { withExtendedLifetime(held) {} }
        try await step.run()
        // It may have been for want of this one.
        if [.patch, .java, .mkgmap].contains(id) { PatchRenewal.shared.forgetFailure() }
    }

    private func step(for id: ToolID, downloading: Bool) -> any InstallStep {
        switch id {
        case .mkgmap: return MkgmapInstall(context: context)
        case .patch: return PatchBuild(context: context)
        case .sea: return DataPackInstall(context: context, pack: .sea)
        case .bounds: return DataPackInstall(context: context, pack: .bounds)
        case .unzip: return PackageInstall(context: context, package: .unzip)
        case .java:
            return downloading || !Installability.detect().canInstall(.java)
                ? JavaInstall(context: context) : PackageInstall(context: context, package: .java)
        }
    }
}
