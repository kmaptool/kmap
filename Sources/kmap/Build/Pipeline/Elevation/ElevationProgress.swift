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

    var hasConverted: Bool { state.withLock { $0.hasConverted } }

    var course: ProgressCourse<ElevationBuildPart> {
        course(of: state.withLock { $0 })
    }

    /// Also after the downloads seemed to be over: what a source lacks is known at its conversion.
    func fetchStarted() {
        state.withLock { $0.fetched = true }
        if context.board.status(of: .elevation) != .running { context.board.set(.elevation, .running) }
    }

    /// The first call stops the clock of the download.
    func downloadsFinished() {
        guard context.board.status(of: .elevation) == .running else { return }
        context.board.set(.elevation, state.withLock { $0.fetched } ? .done : .skipped)
    }

    /// With all the sources done and their tiles converted.
    func fetchFinished() {
        downloadsFinished()
        let tiles = tn("%d elevation tile(s)", relief.store.count()), fetched = state.withLock { $0.fetched }
        context.board.detail(.elevation, fetched ? tiles : tiles + " · " + t("cached"))
    }

    func buildStarted(_ detail: String) {
        guard context.board.status(of: .elevationBuild) != .running else { return }
        context.board.set(.elevationBuild, .running, detail)
    }

    /// - Parameter conversions: the cells expected of each source.
    func planned(conversions: [Int]) {
        state.withLock { $0.conversions = Dictionary(uniqueKeysWithValues: conversions.enumerated().map { ($0, $1) }) }
    }

    /// - Parameter source: its number in the build.
    func conversionStarted(_ source: Int, cells: Int) {
        state.withLock {
            $0.hasConverted = true
            $0.source = source
            $0.converted = 0
            $0.conversions[source] = cells
        }
    }

    func cellConverted() {
        // Shown under the lock, so that the last number is shown last.
        state.withLock { state in
            state.converted += 1
            show(state)
        }
    }

    private func course(of state: ElevationProgressState) -> ProgressCourse<ElevationBuildPart> {
        let recipe = context.recipe
        let gigabytes = Double(extractBytes) / 1_073_741_824
        let traced = recipe.contours ? Double(relief.ground.cells.count) : 0
        return ProgressCourse([
            (
                .convert,
                Double(state.conversions.values.reduce(0, +)) * ElevationBuildPart.secondsPerCell
            ),
            (.water, recipe.contours ? gigabytes * ElevationBuildPart.waterSecondsPerGB : 0),
            (.trace, traced * ElevationBuildPart.secondsPerCell),
            (.summits, recipe.demLayer && recipe.fixSummits ? gigabytes * ElevationBuildPart.summitSecondsPerGB : 0)
        ])
    }

    private func show(_ state: ElevationProgressState) {
        let cells = state.conversions[state.source] ?? 0
        let sources = ProgressCourse(
            state.conversions.sorted { $0.key < $1.key }.map { (part: $0.key, weight: Double($0.value)) }
        )
        let fraction = sources.position(state.source, at: Double(state.converted) / Double(max(1, cells)))
        context.board.detail(
            .elevationBuild,
            t("cells converted: %d/%d", state.converted, cells),
            fraction: course(of: state).position(.convert, at: fraction)
        )
    }
}
