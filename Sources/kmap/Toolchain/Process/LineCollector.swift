import Foundation

/// Fed from any thread: `lock` guards all that changes. Keeps the last lines for an error report.
final class LineCollector: @unchecked Sendable {
    static let tailLength = 40

    private let lock = NSLock()
    /// Bytes: a chunk may end inside a character.
    private var pending: [UInt8] = []
    private var tail: [String] = []
    private let onLine: (String) -> Void

    init(onLine: @escaping (String) -> Void) {
        self.onLine = onLine
    }

    var snapshot: [String] {
        lock.lock()
        defer { lock.unlock() }
        return tail
    }

    func ingest<Bytes: Collection>(bytes chunk: Bytes) where Bytes.Element == UInt8 {
        var complete: [String] = []
        lock.lock()
        pending.append(contentsOf: chunk)
        var lineStart = 0
        var at = 0
        while at < pending.count {
            guard pending[at] == 0x0A else { at += 1; continue }
            let line = String(decoding: pending[lineStart..<at], as: UTF8.self)
            at += 1
            lineStart = at
            guard let cleaned = clean(line) else { continue }
            remember(cleaned)
            complete.append(cleaned)
        }
        if lineStart > 0 { pending.removeFirst(lineStart) }
        lock.unlock()
        for line in complete { onLine(line) }
    }

    func finish() {
        lock.lock()
        let rest = String(decoding: pending, as: UTF8.self)
        pending = []
        lock.unlock()
        guard !rest.isEmpty else { return }
        for line in TextLines.of(rest) where !line.isEmpty {
            guard let cleaned = clean(line) else { continue }
            lock.lock(); remember(cleaned); lock.unlock()
            onLine(cleaned)
        }
    }

    private func remember(_ line: String) {
        tail.append(line)
        let over = tail.count - Self.tailLength
        if over > 0 { tail.removeFirst(over) }
    }

    /// Nil for a line with nothing to read.
    private func clean(_ line: String) -> String? {
        let cleaned = stripControlSequences(line).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
        return cleaned.trimmingCharacters(in: .whitespaces).isEmpty ? nil : cleaned
    }
}
