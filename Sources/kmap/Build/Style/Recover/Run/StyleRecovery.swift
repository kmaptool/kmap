import Foundation

/// Recovers what the codes of a foreign map mean. A compiled map keeps geometry on a grid of 2.4
/// m, so the vertices of an element name the OSM way it was made from, and its tags the rule.
enum StyleRecovery {
    /// kmap makes these without an OSM way: contours, the sea, the background. Not the land, as a
    /// borrowed style may paint 0x27 as something else.
    static let generated: Set<String> = ["L20", "L21", "L22", "A32", "A4A", "A4B"]

    static let mostCores = 16
    /// Elements between 2 looks at progress and cancellation.
    static let progressStride = 4096

    /// Less of the map's data is too little to tell its style. Not a count of elements: a small
    /// region of a large map has plenty.
    static let leastShare = 0.25
    static let wholeEnough = 0.9
    /// The forecast was off by up to 2.
    static let worthARegion = 3

    /// What can be refused before the reading.
    /// - Returns: the frame of the map.
    @discardableResult
    static func checkInputs(img: URL, extracts: [URL]) throws -> BBox {
        guard FileTools.exists(img) else { throw Trouble.noSuchMap(img) }
        let frame = RegionSuggestion.frame(of: img)
        guard frame.isValid else { throw Trouble.noTiles }
        for extract in extracts {
            guard FileTools.exists(extract) else { throw Trouble.noSuchExtract(extract) }
            if let box = (try? PBFReader(url: extract).headerBBox()) ?? nil {
                let bbox = BBox(minLon: box.minLon, minLat: box.minLat, maxLon: box.maxLon, maxLat: box.maxLat)
                if !frame.sidesOf180.contains(where: { bbox.intersection($0).isValid }) {
                    throw Trouble.extractMissesMap(extract, frame)
                }
            }
        }
        return frame
    }

    /// `anyGround` goes on below `leastShare`, where no more can be had. `lookingForMore` reads
    /// the rest of the map for the codes left unsure.
    static func run(
        img: URL,
        extracts explicit: [URL],
        log: Log,
        rulesDirectory: URL? = nil,
        progress: RecoverProgress? = nil,
        anyGround: Bool = false,
        lookingForMore: Bool = false
    ) async throws -> Report {
        // The steps on GCD threads do not see the cancellation of the task.
        let stop = StopFlag()
        return try await withTaskCancellationHandler {
            try await running(
                img: img,
                extracts: explicit,
                log: log,
                rulesDirectory: rulesDirectory,
                progress: progress,
                anyGround: anyGround,
                lookingForMore: lookingForMore,
                stop: stop
            )
        } onCancel: {
            stop.raise()
        }
    }

    private static func running(
        img: URL,
        extracts explicit: [URL],
        log: Log,
        rulesDirectory: URL?,
        progress: RecoverProgress?,
        anyGround: Bool,
        lookingForMore: Bool,
        stop: StopFlag
    ) async throws -> Report {
        var report = Report()
        let frame = try checkInputs(img: img, extracts: explicit)
        report.frame = frame

        let drawn = RegionSuggestion.drawnGround(of: img)
        report.drawn = drawn
        // The extracts given, or every cached one the map draws on.
        let extracts =
            explicit.isEmpty
            ? RegionSuggestion.cachedExtracts(drawnOn: drawn, index: RegionIndex.kept())
            : explicit.map { (file: $0, outline: nil) }
        guard !extracts.isEmpty else { throw Trouble.noExtracts(frame) }
        report.extracts = extracts.map(\.file)

        let (grounds, holders, wholeFrame) = try grounds(of: extracts, frame: frame, named: !explicit.isEmpty, log: log)
        let share = wholeFrame ? 1 : RegionSuggestion.share(of: drawn, on: holders)
        // Before minutes of reading.
        if share < leastShare {
            guard anyGround else { throw Trouble.tooLittleGround(share: share) }
            log.warn(
                "the extracts hold \(Int((share * 100).rounded()))% of the map's data and no more can be had:"
                    + " the style is recovered from what they show"
            )
        }
        report.share = share

        log.step("reading the map's elements")
        progress?.move(to: .reading)
        let dump = try ElementDumper.dump(
            img: img,
            grounds: grounds,
            log: log,
            progress: progress
        )
        report.elements = dump.count
        log.append("\(dump.count) element(s) at the detail level, over the ground searched")
        if let finest = dump.resolutions.max(), finest < GarminGrid.fullResolution {
            log.warn(
                "the detail level is drawn at resolution \(finest), not"
                    + " \(GarminGrid.fullResolution): its vertices are rounded off the grid,"
                    + " and few will match"
            )
        }

        // The hatch of a reserve may be drawn only there.
        let coarse =
            (try? ElementDumper.dump(
                img: img,
                grounds: grounds,
                log: log,
                coarserLevels: true
            )) ?? ElementDumper.Dump()
        let matcher = Matcher(
            dump: dump,
            coarse: coarse,
            frame: frame,
            several: extracts.count > 1,
            stop: stop,
            log: log,
            progress: progress
        )
        for extract in extracts { try await matcher.read(extract.file) }
        let evidence = matcher.finish()
        report.groundTags = matcher.groundTags
        let claimants = ClaimedBuildingPass.claimingKeys(in: RuleFiles(directory: rulesDirectory ?? StyleFolders.base))
        let layer = try ledger(evidence, into: &report, claimedBy: claimants, stop: stop)
        if let code = layer.code {
            log.append(
                "their 0x\(code.dropFirst()) draws the buildings another rule claims:"
                    + " \(layer.drawn) of \(layer.buildings) identified"
            )
        }
        let typDefined = typDefined(in: img)

        try Task.checkCancellation()
        progress?.move(to: .deriving)
        let rules = rulesDirectory.map { DefaultRuleBook.load(from: $0) } ?? DefaultRuleBook.load()
        try derive(
            evidence,
            into: &report,
            rules: rules,
            typDefined: typDefined,
            ground: report.groundTags,
            stop: stop
        )
        try Task.checkCancellation()
        if lookingForMore, !wholeFrame, share < wholeEnough {
            log.step("looking over the rest of the map for the codes not settled")
            let left = try remainder(of: img, off: grounds, outcomes: report.outcomes, rules: rules, stop: stop)
            log.append(
                "\(left.unsettled) of the map's \(left.codes) code(s) are not settled: \(left.tooFew) seen too little,"
                    + " \(left.never) never, \(left.mixed) with witnesses that disagree"
            )
            report.remainder = left
        }
        recoverStyle(from: img, into: &report, log: log, rulesDirectory: rulesDirectory)
        // A caller writes what is returned.
        try Task.checkCancellation()
        return report
    }
}
