import Foundation

enum ToolSwap {
    /// Removing a JDK on Windows is slow.
    private static let longestWait: TimeInterval = 120
    private static let pollInterval: TimeInterval = 0.25

    /// Held shared by a build. A tool replaced under it fails it, and Windows moves no open file.
    static var inUseLock: URL { Paths.locks.appendingPathComponent("tools-in-use.lock") }

    /// Held for the moment of a replacement.
    static var swapsLock: URL { Paths.locks.appendingPathComponent("tool-swaps.lock") }

    static func refuseWhileBuilding() throws { try whileUnused {} }

    /// Runs `body` with no build running or starting. Fails at once while one runs.
    /// - Parameter waiting: for the replacement of another install.
    static func whileUnused<T>(waiting: Bool = true, _ body: () throws -> T) throws -> T {
        Folders.ensure(Paths.locks)
        var held = HeldLock(trying: inUseLock)
        if held == nil, !waiting, HeldLock(trying: swapsLock) == nil {
            throw InstallError(t("another install is putting its tools in place — try again in a moment"))
        }
        // A replacement holds both locks, a build only that of the tools. The 2nd check is for a
        // replacement that does not have the other lock yet.
        let deadline = Date().addingTimeInterval(waiting ? longestWait : 0)
        var looks = 0
        while held == nil, Date() < deadline, looks < 2 || HeldLock(trying: swapsLock) == nil {
            looks += 1
            Thread.sleep(forTimeInterval: pollInterval)
            held = HeldLock(trying: inUseLock)
        }
        guard let held else {
            throw InstallError(t("a build or a patch rebuild is using these tools — try again once it ends"))
        }
        return try withExtendedLifetime(held) { try body() }
    }

    static func alone<T>(_ body: () throws -> T) rethrows -> T {
        Folders.ensure(Paths.locks)
        return try FileLock.holding(swapsLock, body)
    }

    /// All or none.
    /// - Parameter tool: a tool that a build may be running.
    static func replace(_ pairs: [(destination: URL, fresh: URL)], sparing tool: URL?) throws {
        let replace = { try alone { try FileReplacement.replace(pairs) } }
        if let tool, FileTools.exists(tool) { try whileUnused(replace) } else { try replace() }
    }

    /// Restores a tool set aside by an interrupted install, see `FileReplacement.replace`.
    static func settleInterrupted(in tools: URL = Paths.tools) {
        let mkgmap = tools.appendingPathComponent(MkgmapRelease.folder.lastPathComponent)
        // Both jars run with the same libraries.
        let jars = [MkgmapRelease.jarName, MkgmapPatch.jarName].map { mkgmap.appendingPathComponent($0) }
        alone {
            for tool in [tools.appendingPathComponent(OwnJava.home.lastPathComponent), mkgmap] {
                FileReplacement.settle([tool])
            }
            FileReplacement.settle(jars + [MkgmapJar.libraries(beside: jars[0])])
            FileReplacement.removeCopies(in: mkgmap)
            for pack in DataPack.all {
                let file = tools.appendingPathComponent(pack.file.lastPathComponent)
                FileReplacement.settle([FileTools.resolvingLinks(file)])
            }
        }
    }
}
