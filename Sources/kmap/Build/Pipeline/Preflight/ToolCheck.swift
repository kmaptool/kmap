import Foundation

struct ToolCheck: BuildStep {
    let context: BuildContext

    /// Also renews a stale mkgmap patch.
    func run() async throws {
        guard toolchain.findJava() != nil else { throw BuildError.noJava }
        guard toolchain.findMkgmap() != nil else { throw BuildError.noMkgmap }
        if toolchain.patchIsStale {
            board.detail(.preflight, t("rebuilding the mkgmap patch"))
            let older = Toolchain.patchState(of: Toolchain.patchedMkgmapURL).version < Toolchain.patchVersion
            log.step(
                older
                    ? "the mkgmap patch is from an older kmap, rebuilding it"
                    : "the mkgmap patch is built for a newer Java than this one, rebuilding it"
            )
            if await toolchain.renewStalePatch(log: log) {
                log.ok("the mkgmap patch is rebuilt")
            } else {
                log.warn("building without the patch, as with the stock mkgmap")
            }
        }
    }
}
