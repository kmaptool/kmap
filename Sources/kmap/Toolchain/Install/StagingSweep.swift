import Foundation

/// What installs cut short left in the tools folder. Each kind is taken only under its install
/// lock, which an install under way holds, and only for a rename: deleting a JDK takes a while.
enum StagingSweep {
    static let java = "jdk-unpack-"
    static let mkgmap = "unpack-"
    static let patch = "mkgmap-patch-"
    static let freshMkgmap = "mkgmap.new"

    private static let javaArchive = "OpenJDK"
    /// Renamed so, it belongs to no install.
    private static let discarded = "discarded-"

    static func run(in tools: URL = Paths.tools, locks: URL = Paths.locks) {
        ToolSwap.settleInterrupted(in: tools)
        for lock in [InstallLock.java, .mkgmap] { discard(lock, in: tools, locks: locks) }
        for entry in entries(of: tools) where entry.lastPathComponent.hasPrefix(discarded) {
            FileTools.removeIfPresent(entry)
        }
    }

    private static func discard(_ lock: InstallLock, in tools: URL, locks: URL) {
        // The parts of a download are resumed, and `PartFiles` sweeps them later.
        let owned = entries(of: tools).filter {
            !PartFiles.isDownloadTail("." + $0.pathExtension) && isLeft($0.lastPathComponent, by: lock)
        }
        guard !owned.isEmpty else { return }
        Paths.ensure(locks)
        guard let taken = HeldLock(trying: locks.appendingPathComponent(lock.rawValue)), taken.isHeld else { return }
        withExtendedLifetime(taken) {
            // Not waited for: the lock refuses installs meanwhile. A refused one goes next time.
            for entry in owned {
                try? FileTools.rename(
                    entry,
                    to: tools.appendingPathComponent(discarded + UUID().uuidString),
                    waiting: false
                )
            }
        }
    }

    private static func entries(of tools: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: tools, includingPropertiesForKeys: nil)) ?? []
    }

    private static func isLeft(_ name: String, by lock: InstallLock) -> Bool {
        switch lock {
        case .java: return name.hasPrefix(java) || name.hasPrefix(javaArchive)
        case .mkgmap: return name.hasPrefix(mkgmap) || name.hasPrefix(patch) || name == freshMkgmap
        }
    }
}
