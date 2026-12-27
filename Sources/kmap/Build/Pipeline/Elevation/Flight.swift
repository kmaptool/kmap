import Foundation

/// Byte totals across every download lane, settled and in flight both.
final class Flight: Sendable {
    private let state = Locked<(live: [ObjectIdentifier: Downloader], settled: Int64)>(([:], 0))

    var received: Int64 {
        state.withLock { state in state.settled + state.live.values.reduce(0) { $0 + $1.progress.received } }
    }

    func joined(_ downloader: Downloader) {
        state.withLock { $0.live[ObjectIdentifier(downloader)] = downloader }
    }

    /// What it received stays counted, whole file or not.
    func left(_ downloader: Downloader) {
        state.withLock { state in
            state.live[ObjectIdentifier(downloader)] = nil
            state.settled += downloader.progress.received
        }
    }
}
