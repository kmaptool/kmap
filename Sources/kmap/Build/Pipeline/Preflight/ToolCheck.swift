import Foundation

struct ToolCheck: BuildStep {
    let context: BuildContext

    private var reason: String {
        let patch = PatchedJar.state(of: MkgmapPatch.jar)
        if patch.isPresent, !patch.isCurrent { return "is from an older kmap" }
        return patch.isTooNew(for: toolchain.findJava()?.major)
            ? "is built for a newer Java than this one" : "does not run"
    }

    /// Also renews a stale mkgmap patch.
    func run() async throws {
        guard let java = toolchain.findJava() else { throw BuildError.noJava }
        guard let mkgmap = toolchain.findMkgmap() else { throw BuildError.noMkgmap }
        warnOfSettings(java, mkgmap)
        guard toolchain.patchIsStale else { return }
        if PatchRenewal.shared.failure == nil {
            board.detail(.preflight, t("rebuilding the mkgmap patch"))
            log.step("the mkgmap patch \(reason), rebuilding it")
        }
        if await PatchRenewal.shared.run(toolchain, log: log) {
            log.ok("the mkgmap patch is rebuilt")
        } else {
            log.warn("building without the patch, as with the stock mkgmap")
        }
    }

    private func warnOfSettings(_ java: JavaRuntime, _ mkgmap: MkgmapJar) {
        let named = toolchain.javaSearch.configured
        if !named.isEmpty, named != java.path {
            log.warn("java in the settings, \(named), does not work - using \(java.path)")
        }
        if let jar = toolchain.mkgmapSearch.configured, jar != mkgmap.url {
            let named = PathText.display(jar), used = PathText.display(mkgmap.url)
            log.warn("mkgmap.jar in the settings, \(named), does not work - using \(used)")
        }
    }
}
