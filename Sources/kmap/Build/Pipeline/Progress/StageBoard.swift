import Foundation

final class StageBoard: Sendable {
    static let progressTick: UInt64 = 200_000_000
    static let watchTick: UInt64 = 500_000_000

    private let state: Locked<StageBoardState>

    init() {
        state = Locked(
            StageBoardState(
                stages: Dictionary(
                    uniqueKeysWithValues: StageID.allCases.map { ($0, BuildStage(id: $0)) }
                )
            )
        )
    }

    var stages: [BuildStage] {
        state.withLock { state in StageID.allCases.compactMap { state.stages[$0] } }
    }

    var running: [StageID] {
        stages.filter { $0.status == .running }.map(\.id)
    }

    func status(of id: StageID) -> StageStatus {
        state.withLock { $0.stages[id]?.status ?? .pending }
    }

    func detail(of id: StageID) -> String? {
        state.withLock { $0.stages[id]?.detail }
    }

    func highWater(raisedTo overall: Double) -> Double {
        state.withLock {
            $0.overallHighWater = max($0.overallHighWater, overall)
            return $0.overallHighWater
        }
    }

    func set(_ id: StageID, _ status: StageStatus, _ detail: String? = nil, fraction: Double? = nil) {
        // Outside the lock, as it asks the system.
        let ending = status == .done || status == .failed || status == .skipped
        let peak = ending ? Machine.memoryInUse() : 0
        state.withLock {
            guard !$0.closed else { return }
            var stage = $0.stages[id] ?? BuildStage(id: id)
            if status == .running, stage.status != .running {
                if stage.startedAt == nil { stage.startedAt = Date() }
                stage.fraction = nil
            }
            // One skipped before it began took nothing.
            if ending, status != .skipped || stage.startedAt != nil {
                if let started = stage.startedAt { stage.seconds = Date().timeIntervalSince(started) }
                stage.peakBytes = peak
            }
            stage.status = status
            if let detail { stage.detail = detail }
            if let fraction { stage.advance(to: fraction) }
            $0.stages[id] = stage
        }
    }

    /// For another piece of work: `advance(to:)` never moves back.
    func beginPhase(_ id: StageID, _ text: String) {
        change(id) {
            $0.detail = text
            $0.fraction = nil
        }
    }

    /// Not shown as working while every lane waits.
    func waiting<T: Sendable>(_ id: StageID, until body: @Sendable () async throws -> T) async rethrows -> T {
        beginWaiting(id)
        defer { endWaiting(id) }
        return try await body()
    }

    func beginWaiting(_ id: StageID) {
        change(id) { $0.waiters += 1 }
    }

    func endWaiting(_ id: StageID) {
        change(id) { $0.waiters = max(0, $0.waiters - 1) }
    }

    func beginLane(_ id: StageID) {
        change(id) { $0.lanes += 1 }
    }

    func endLane(_ id: StageID) {
        change(id) { $0.lanes = max(0, $0.lanes - 1) }
    }

    /// A held stage was never shown as started, so it goes back to pending.
    func stop(_ reason: String) {
        let ending = Machine.memoryInUse()
        state.withLock { state in
            let all = StageID.allCases.compactMap { state.stages[$0] }
            for var stage in all where stage.status == .running {
                if stage.isHeld(among: all) {
                    stage.status = .pending
                    stage.detail = ""
                    stage.fraction = nil
                    stage.startedAt = nil
                } else {
                    stage.status = .failed
                    stage.detail = reason
                    if let started = stage.startedAt { stage.seconds = Date().timeIntervalSince(started) }
                    stage.peakBytes = ending
                }
                stage.waiters = 0
                stage.lanes = 0
                state.stages[stage.id] = stage
            }
            state.closed = true
        }
    }

    func advance(_ id: StageID, fraction: Double) {
        change(id) { $0.advance(to: fraction) }
    }

    func report(_ id: StageID) -> ProgressReport {
        ProgressReport { [self] in advance(id, fraction: $0) }
    }

    func detail(_ id: StageID, _ text: String, fraction: Double? = nil) {
        change(id) {
            $0.detail = text
            if let fraction { $0.advance(to: fraction) }
        }
    }

    func close() {
        state.withLock { $0.closed = true }
    }

    private func change(_ id: StageID, _ body: (inout BuildStage) -> Void) {
        state.withLock {
            guard !$0.closed else { return }
            var stage = $0.stages[id] ?? BuildStage(id: id)
            body(&stage)
            $0.stages[id] = stage
        }
    }
}
