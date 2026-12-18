import Foundation

struct PatchRemoval {
    let toolchain: Toolchain
    let log: Log
    /// Builds went without it.
    var isUnused = false

    func run() throws {
        defer { toolchain.invalidate() }
        // A rebuild would put it back.
        let held = try InstallLock.mkgmap.hold()
        defer { withExtendedLifetime(held) {} }
        // Called on the thread that draws.
        try ToolSwap.whileUnused(waiting: false) {
            try ToolSwap.alone {
                guard FileTools.exists(MkgmapPatch.jar) else {
                    throw InstallError(t("the patched mkgmap is not there"))
                }
                log.step(t("removing the patched mkgmap"))
                try FileTools.remove(MkgmapPatch.jar)
                WarmStartFiles.forgetAll(for: MkgmapPatch.jar)
                log.ok(isUnused ? t("removed") : t("removed — builds will use the stock mkgmap"))
            }
        }
    }
}
