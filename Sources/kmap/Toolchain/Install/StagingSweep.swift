import Foundation

/// What installs cut short left in the tools folder. Each kind is taken only under its install
/// lock, which an install under way holds, and only for a rename: deleting a JDK takes a while.
enum StagingSweep {
    static let java = "jdk-unpack-"
    static let mkgmap = "unpack-"
    static let patch = "mkgmap-patch-"

    private static let javaArchive = "jdk-download-", mkgmapArchive = "mkgmap-download-"
    /// Renamed so, it belongs to no install.
    private static let discarded = "discarded-"
    private static let idLength = 8

    static func run(in tools: URL = Paths.tools, locks: URL = Paths.locks) {
        ToolSwap.settleInterrupted(in: tools)
        for lock in [InstallLock.java, .mkgmap] { discard(lock, in: tools, locks: locks) }
        for entry in entries(of: tools) where isMarked(entry.lastPathComponent, discarded) {
            FileTools.removeIfPresent(entry)
        }
    }

    /// A name that no other folder has.
    static func folder(_ kind: String, in tools: URL = Paths.tools) -> URL {
        tools.appendingPathComponent(kind + UUID().uuidString.prefix(idLength), isDirectory: true)
    }

    /// Where an install downloads its archive, by the name of that, so that the next one goes on
    /// with it. A person may have one of the plain name.
    static func archive(_ name: String, for lock: InstallLock) -> URL {
        Paths.tools.appendingPathComponent(prefix(of: lock) + name)
    }

    static func isArchive(_ name: String) -> Bool {
        name.hasPrefix(javaArchive) || name.hasPrefix(mkgmapArchive)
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
                    to: folder(discarded, in: tools),
                    waiting: false
                )
            }
        }
    }

    private static func entries(of tools: URL) -> [URL] {
        (try? FileTools.entries(of: tools)) ?? []
    }

    private static func isLeft(_ name: String, by lock: InstallLock) -> Bool {
        switch lock {
        case .java: return isMarked(name, java) || name.hasPrefix(prefix(of: lock))
        case .mkgmap:
            return [mkgmap, patch].contains { isMarked(name, $0) } || name.hasPrefix(prefix(of: lock))
        }
    }

    private static func prefix(of lock: InstallLock) -> String {
        switch lock {
        case .java: return javaArchive
        case .mkgmap: return mkgmapArchive
        }
    }

    /// Whether `folder` made the name.
    private static func isMarked(_ name: String, _ kind: String) -> Bool {
        let id = name.dropFirst(kind.count)
        return name.hasPrefix(kind) && id.count == idLength && id.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}
