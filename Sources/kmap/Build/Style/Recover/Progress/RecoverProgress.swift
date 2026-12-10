import Foundation

/// What the recovery is doing now, for a screen to draw: the pipeline writes, the render loop
/// reads, a lock between them.
final class RecoverProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var stage: RecoverStage = .preparing
    private var done = 0
    private var total = 0

    var snapshot: RecoverSnapshot {
        lock.lock(); defer { lock.unlock() }
        return RecoverSnapshot(stage: stage, done: done, total: total)
    }

    func move(to next: RecoverStage) {
        lock.lock(); defer { lock.unlock() }
        stage = next
        done = 0
        total = 0
    }

    func advance(_ many: Int) {
        lock.lock(); defer { lock.unlock() }
        done += many
    }

    func count(_ soFar: Int, of whole: Int = 0) {
        lock.lock(); defer { lock.unlock() }
        done = soFar
        if whole > 0 { total = whole }
    }
}
