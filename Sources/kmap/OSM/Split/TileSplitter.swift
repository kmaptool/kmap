import Foundation

/// Splits OSM extracts into map tiles. What touches several tiles is written whole to each.
struct TileSplitter {
    private enum Phase { case measure, place, plan, write }

    private let options: SplitOptions
    private let log: (String) -> Void
    private let inputs: SplitInputs
    private let progress: ProgressReport
    private let course: ProgressCourse<Phase>

    /// - Parameter shouldStop: true ends the split with a `CancellationError` and no tiles.
    init(
        options: SplitOptions,
        progress: ProgressReport = .silent,
        shouldStop: @escaping () -> Bool = { false },
        log: @escaping (String) -> Void
    ) {
        self.options = options
        self.progress = progress
        self.log = log
        inputs = SplitInputs(options.inputs, shouldStop: shouldStop)
        // Weighted by seconds on Germany.
        course = ProgressCourse([
            (.measure, options.areas == nil ? 1.8 : 0), (.place, 4.4), (.plan, 32.9), (.write, 39.7)
        ])
    }

    func run() throws -> SplitResult {
        try options.validate()
        var clock = StepClock(log: log)

        let (areas, counted) = try chooseAreas()
        try options.check(tiles: areas.count)
        log("\(areas.count) tile area(s)")
        clock.took("chose the areas")
        try inputs.stopIfAsked()

        let lookup = AreaLookup(areas: areas, shapeOverlap: options.shapeOverlap)
        let placer = NodePlacer(inputs: inputs, lookup: lookup, log: log)
        let nodes = try placer.place(counted: counted, report: report(.place))
        clock.took("placed every node")
        try inputs.stopIfAsked()

        let plan = try SplitPlanner.plan(
            inputs,
            nodes: nodes,
            areas: areas,
            shapeOverlap: options.shapeOverlap,
            log: log,
            report: report(.plan)
        )
        clock.took("worked out what spans tiles")
        try inputs.stopIfAsked()

        let tiles = try TileOutput(inputs: inputs, nodes: nodes, plan: plan, log: log).write(
            areas,
            to: options.outputDirectory,
            mapID: options.mapID,
            report: report(.write)
        )
        clock.took("wrote the tiles")
        return try TileListing(tiles: tiles, description: options.description).write(to: options.outputDirectory)
    }

    /// Nothing is counted where the areas were given.
    private func chooseAreas() throws -> (areas: [TileArea], counted: Int?) {
        if let given = options.areas {
            let snapped = GridSnap.snapped(given)
            if snapped != given { log("the areas are moved onto the grid of \(MapUnits.grain) map units") }
            // Halves of a re-split can meet on a round coordinate.
            return (BoundaryNudge.offPowersOfTwo(snapped), nil)
        }
        let reader = DensityReader(inputs: inputs, outlines: options.outlines, log: log)
        let parts = try reader.read(report: report(.measure))
        let counted = parts.reduce(0) { $0 + $1.total }
        guard counted > 0 else { throw SplitTrouble.empty }
        let cap = options.nodesPerTile(of: counted)
        let areas = try parts.flatMap { try AreaCutter(density: $0, cap: cap).areas() }
            .sorted { ($0.minLat, $0.minLon) < ($1.minLat, $1.minLon) }
        return (BoundaryNudge.offPowersOfTwo(areas), counted)
    }

    private func report(_ phase: Phase) -> ProgressReport { progress.part(phase, of: course) }
}
