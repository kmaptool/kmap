import Foundation

/// The download cost of the elevation sources on the form, kept until the list changes.
@MainActor
final class ElevationCostProbe {
    private(set) var estimates: [ElevationEstimate] = []
    private(set) var isRunning = false
    private var estimatedFor = ""
    /// The estimate under way and its sources. It is stopped for other sources, or once the screen
    /// is gone.
    private var work: Task<Void, Never>?
    private var runningFor = ""

    deinit { work?.cancel() }

    /// Whether `estimates` are of the latest sources.
    var hasAnswered: Bool { !isRunning && !estimatedFor.isEmpty }

    /// Re-estimates where the figure is not of `sources`. Empty sources, of a build without
    /// elevation, cost nothing.
    func refresh(sources: String, regions: [Region]) {
        if isRunning && runningFor == sources { return }
        stop()
        guard sources != estimatedFor else { return }
        guard !sources.isEmpty else {
            estimates = []
            estimatedFor = ""
            return
        }
        isRunning = true
        runningFor = sources
        work = Task { [weak self] in
            let estimate = await ElevationCost().estimate(
                DEMSourceList(sources),
                cells: ElevationFootprint.cells(of: regions)
            )
            await MainActor.run {
                // Checked here, as a stop comes from the main actor.
                guard !Task.isCancelled, let self else { return }
                self.estimates = estimate
                self.estimatedFor = sources
                self.isRunning = false
                self.work = nil
            }
        }
    }

    /// The next refresh estimates again.
    func forget() {
        stop()
        estimates = []
        estimatedFor = ""
    }

    func stop() {
        work?.cancel()
        work = nil
        isRunning = false
    }
}
