import Foundation

/// Java and mkgmap as this machine has them, kept until `invalidate()`.
final class Toolchain: Sendable {
    let settings: SettingsStore

    private let java = ProbeCache<JavaRuntime?>()
    private let kit = ProbeCache<JavaRuntime?>()
    private let mkgmap = ProbeCache<MkgmapJar?>()
    private let report = ProbeCache<[ToolStatus]>()

    init(settings: SettingsStore) { self.settings = settings }

    var canBuild: Bool { findJava() != nil && findMkgmap() != nil }

    var mkgmapIsPatched: Bool { findMkgmap().map { PatchedJar.state(of: $0.url).isCurrent } ?? false }

    /// Whether the jar in the settings is in use, and goes before the patched one.
    var patchIsOverridden: Bool {
        guard let url = findMkgmap()?.url else { return false }
        return url == mkgmapSearch.configured && !url.sameFile(as: MkgmapPatch.jar)
    }

    var patchUse: PatchUse {
        // First: the search puts back a jar set aside by an install cut short.
        let mkgmap = findMkgmap()
        guard FileTools.exists(MkgmapPatch.jar) else { return .absent }
        if let mkgmap, mkgmap.url.sameFile(as: MkgmapPatch.jar) { return .inUse }
        return patchIsOverridden ? .overridden : .passedOver
    }

    /// A jar without its marker is a stock one.
    var patchIsStale: Bool {
        let use = patchUse
        let patch = PatchedJar.state(of: MkgmapPatch.jar)
        switch use {
        case .absent, .overridden: return false
        case .inUse: return patch.isPresent && !patch.isCurrent
        // With nothing else to run, only a patch that has been asked for is built.
        case .passedOver: return findJava() != nil && (patch.isPresent || findMkgmap() != nil)
        }
    }

    var javaSearch: JavaSearch { JavaSearch(settings: settings.settings) }

    var mkgmapSearch: MkgmapSearch { MkgmapSearch(settings: settings.settings) }

    func invalidate() {
        // The archiver first: a report made meanwhile uses it.
        Archive.forget()
        java.forget()
        kit.forget()
        mkgmap.forget()
        report.forget()
    }

    func findJava() -> JavaRuntime? {
        present({ FileTools.isExecutable($0.path) }) {
            java.value {
                ToolSwap.settleInterrupted()
                return javaSearch.first()
            }
        }
    }

    /// Not always the one that runs mkgmap.
    func findJavaKit() -> JavaRuntime? {
        present({ FileTools.isExecutable($0.path) }) { kit.value { javaSearch.first(compilerNeeded: true) } }
    }

    func findMkgmap() -> MkgmapJar? {
        present({ FileTools.exists($0.url) }) {
            mkgmap.value {
                ToolSwap.settleInterrupted()
                return findJava().flatMap(mkgmapSearch.first)
            }
        }
    }

    func status() -> [ToolStatus] {
        report.value { ToolReport(toolchain: self).rows() }
    }

    /// Looks again for a tool that is gone: another kmap may have replaced it.
    private func present<Tool>(_ isThere: (Tool) -> Bool, _ find: () -> Tool?) -> Tool? {
        guard let found = find() else { return nil }
        guard !isThere(found) else { return found }
        invalidate()
        return find()
    }
}
