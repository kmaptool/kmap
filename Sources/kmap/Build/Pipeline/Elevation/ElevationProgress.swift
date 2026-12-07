import Foundation

/// The download and the processing. Several sources reach each, and the halves overlap.
final class ElevationProgress: Sendable {
    let context: BuildContext
    let relief: Relief
    let extractBytes: Int64
    private let state = Locked(ElevationProgressState())

    init(context: BuildContext, relief: Relief, extractBytes: Int64) {
        self.context = context
        self.relief = relief
        self.extractBytes = extractBytes
    }

    var hasConverted: Bool { state.withLock { $0.converting > 0 } }

    var course: ProgressCourse<ElevationBuildPart> {
        let recipe = context.recipe
        let gigabytes = Double(extractBytes) / 1_073_741_824
        let traced = recipe.contours ? Double(relief.ground.cells.count) : 0
        return ProgressCourse([
            (.convert, Double(state.withLock { $0.converting }) * ElevationBuildPart.secondsPerCell),
            (.water, recipe.contours ? gigabytes * ElevationBuildPart.waterSecondsPerGB : 0),
            (.trace, traced * ElevationBuildPart.secondsPerCell),
            (.summits, recipe.demLayer && recipe.fixSummits ? gigabytes * ElevationBuildPart.summitSecondsPerGB : 0)
        ])
    }

    func fetchStarted() { state.withLock { $0.fetched = true } }

    /// The first to say so stops the download's clock.
    func downloadsFinished() {
        guard context.board.status(of: .elevation) == .running else { return }
        let tiles = tn("%d elevation tile(s)", relief.store.count())
        if state.withLock({ $0.fetched }) {
            context.board.set(.elevation, .done, tiles)
        } else {
            context.board.set(.elevation, .skipped, tiles + " · " + t("cached"))
        }
    }

    func buildStarted(_ detail: String) {
        guard context.board.status(of: .elevationBuild) != .running else { return }
        context.board.set(.elevationBuild, .running, detail)
    }

    func conversionStarted(_ cells: Int) { state.withLock { $0.converting += cells } }

    func cellConverted() {
        let (done, cells) = state.withLock { state in
            state.converted += 1
            return (state.converted, state.converting)
        }
        context.board.detail(
            .elevationBuild,
            t("cells converted: %d/%d", done, cells),
            fraction: course.position(.convert, at: Double(done) / Double(max(1, cells)))
        )
    }
}
