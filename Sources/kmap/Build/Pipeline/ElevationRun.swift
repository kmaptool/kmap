import Foundation

/// The elevation stage running beside the split, for as long as the build needs it.
final class ElevationRun: BuildStep {
    let context: BuildContext
    private let task = Locked<Task<[URL], Error>?>(nil)

    init(_ context: BuildContext) {
        self.context = context
    }

    /// - Returns: the contours, once traced.
    func start(_ stage: ElevationStage, on extracts: [URL]) -> Task<[URL], Error> {
        let contours = Task { try await stage.run(extracts) }
        task.withLock { $0 = contours }
        // The main task may be waiting for it, and a cancelled task is not released from a wait.
        control.onCancel { contours.cancel() }
        return contours
    }

    /// Stopped for another run, its stages go back to pending; stopped by a failure, they stay for
    /// the end.
    func settle(puttingStagesBack: Bool) async {
        let running = task.withLock { $0 }
        await control.settling {
            running?.cancel()
            _ = await running?.result
        }
        guard puttingStagesBack else { return }
        for id in [StageID.elevation, .elevationBuild] where board.status(of: id) == .running {
            board.set(id, .pending, "")
        }
    }
}
