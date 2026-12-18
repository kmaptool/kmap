import Foundation

/// Written by the install, read by the screen. `lock` guards all that changes.
final class InstallProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var _tool = ""
    private var _stage = ""
    private var _download: DownloadProgress?
    private var _index = 0
    private var _of = 0

    var tool: String { lock.withLock { _tool } }

    var stage: String { lock.withLock { _stage } }

    /// Nil outside a download.
    var fraction: Double? {
        guard let download = lock.withLock({ _download }), download.total > 0 else { return nil }
        return download.fraction
    }

    var bytes: (received: Int64, total: Int64)? {
        guard let download = lock.withLock({ _download }), download.total > 0 else { return nil }
        return (download.received, download.total)
    }

    var rate: Double? {
        guard let download = lock.withLock({ _download }) else { return nil }
        let rate = download.rate
        return rate > 0 ? rate : nil
    }

    var eta: Double? {
        guard let download = lock.withLock({ _download }), download.total > 0 else { return nil }
        let eta = download.eta
        return eta.isFinite ? eta : nil
    }

    /// In a run of several, from 1.
    var position: (index: Int, of: Int) { lock.withLock { (_index, _of) } }

    func begin(_ tool: String, index: Int = 0, of count: Int = 0) {
        lock.withLock {
            _tool = tool
            _stage = ""
            _download = nil
            _index = index
            _of = count
        }
    }

    func step(_ stage: String) {
        lock.withLock {
            _stage = stage
            _download = nil
        }
    }

    func downloading(_ stage: String, _ download: DownloadProgress) {
        lock.withLock {
            _stage = stage
            _download = download
        }
    }

    func finish() {
        lock.withLock {
            _stage = ""
            _download = nil
        }
    }
}
