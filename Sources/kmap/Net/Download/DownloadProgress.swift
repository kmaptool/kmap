import Foundation

#if canImport(FoundationNetworking)
// On other platforms URLSession is in a module of its own.
import FoundationNetworking
#endif

/// The live state of a download. `lock` guards all of it, for any thread.
final class DownloadProgress: @unchecked Sendable {
    /// Between the parts of a progress line.
    static let separator = "  ·  "

    private let lock = NSLock()

    private var _total: Int64 = 0
    private var _received: Int64 = 0
    private var _perPart: [Int64] = []
    private var _startedAt = Date()
    private var _resumedBytes: Int64 = 0
    private var _stage: String = "preparing"

    var total: Int64 { lock.withLock { _total } }
    var received: Int64 { lock.withLock { _received } }
    var stage: String { lock.withLock { _stage } }

    var fraction: Double {
        lock.withLock { _total > 0 ? Double(_received) / Double(_total) : 0 }
    }

    /// Bytes per second over this run, excluding what was already on disk.
    var rate: Double {
        lock.withLock {
            let elapsed = Date().timeIntervalSince(_startedAt)
            guard elapsed > 0.5 else { return 0 }
            return Double(_received - _resumedBytes) / elapsed
        }
    }

    /// Infinity where there is not enough to estimate from.
    var eta: Double {
        lock.withLock {
            Remaining.seconds(
                received: _received,
                total: _total,
                elapsed: Date().timeIntervalSince(_startedAt),
                alreadyOnDisk: _resumedBytes
            ) ?? .infinity
        }
    }

    func begin(total: Int64, partTotals: [Int64], alreadyOnDisk: Int64) {
        lock.withLock {
            _total = total
            _perPart = Array(repeating: 0, count: partTotals.count)
            _received = alreadyOnDisk
            _resumedBytes = alreadyOnDisk
            _startedAt = Date()
        }
    }

    func seedPart(_ index: Int, bytes: Int64) {
        lock.withLock {
            guard _perPart.indices.contains(index) else { return }
            _perPart[index] = bytes
        }
    }

    /// A part fetched again from its first byte: what it had counted is uncounted.
    func restartPart(_ index: Int) {
        lock.withLock {
            guard _perPart.indices.contains(index) else { return }
            _received -= _perPart[index]
            _perPart[index] = 0
        }
    }

    func advance(part index: Int, by n: Int64) {
        lock.withLock {
            guard _perPart.indices.contains(index) else { return }
            _perPart[index] += n
            _received += n
        }
    }

    /// Of the other parts.
    func received(besides index: Int) -> Int64 {
        lock.withLock { _received - (_perPart.indices.contains(index) ? _perPart[index] : 0) }
    }

    func setStage(_ s: String) { lock.withLock { _stage = s } }

    /// The size, the speed and the time left, for a stage. The time is given by the caller: that of
    /// this file, or of a whole stage.
    func line(secondsLeft: Double?) -> String {
        var parts = ["\(Fmt.bytes(received)) / \(Fmt.bytes(total))", Fmt.rate(rate)]
        if let secondsLeft, secondsLeft.isFinite {
            parts.append(t("%@ left", Fmt.duration(secondsLeft)))
        }
        return parts.joined(separator: Self.separator)
    }
}

private extension NSLock {
    private func withLock<T>(_ body: () -> T) -> T {
        lock(); defer { unlock() }
        return body()
    }
}
