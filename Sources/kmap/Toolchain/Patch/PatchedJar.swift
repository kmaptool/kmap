import Foundation

/// Kept until the jar changes: a read runs the archiver 2 times.
enum PatchedJar {
    private static let known = Locked<[String: (stamp: String, state: PatchState)]>([:])

    static func state(of jar: URL) -> PatchState {
        guard FileTools.exists(jar) else { return PatchState() }
        let file = FileTools.resolvingLinks(jar)
        let modified = FileTools.modified(of: file)?.timeIntervalSince1970 ?? 0
        let stamp = "\(file.path) \(FileTools.size(of: file)) \(modified)"
        if let held = known.withLock({ $0[jar.path] }), held.stamp == stamp { return held.state }
        let (state, settled) = read(jar)
        if settled { known.withLock { $0[jar.path] = (stamp, state) } }
        return state
    }

    /// `settled` is false where the archiver did not start.
    private static func read(_ jar: URL) -> (state: PatchState, settled: Bool) {
        guard let archive = Archive.current else { return (PatchState(), false) }
        let list = archive.listing(of: jar)
        guard let names = ProcessProbe.capture(list.executable, list.arguments) else { return (PatchState(), false) }
        guard names.contains(PatchMarker.name) else { return (PatchState(), true) }
        let entry = archive.read(PatchMarker.name, from: jar)
        guard let text = ProcessProbe.capture(entry.executable, entry.arguments) else {
            return (PatchState(version: 1), false)
        }
        return (PatchMarker.parse(text), true)
    }
}
