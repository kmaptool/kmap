import Foundation

/// Recovers the meaning of the codes of a foreign map. Geometry is on a 2.4 m grid, so the vertices
/// of an element identify its OSM way, and the tags of the way the rule.
struct StyleRecovery {
    /// Made without an OSM way: contours, the sea, the background. Not the land, as a borrowed
    /// style may paint 0x27 as something else.
    private static let generated: [ElementKind: Set<Int>] = [.line: [0x20, 0x21, 0x22], .area: [0x32, 0x4a, 0x4b]]

    /// The least share of the map's data. Not a count of elements: a small region of a large map
    /// has plenty.
    static let leastShare = 0.25
    static let wholeEnough = 0.9
    /// The least forecast of settled codes to read a region for. It is off by up to 2.
    static let worthARegion = 3

    let img: URL
    /// The extracts named by hand. Without any, the cached ones the map draws on are read.
    let extracts: [URL]
    let log: Log
    var rulesDirectory: URL? = nil
    var progress: RecoverProgress? = nil
    /// Go on below `leastShare` where no more ground is available.
    var anyGround = false
    var lookingForMore = false

    static func isGenerated(_ kind: ElementKind, _ type: Int) -> Bool { generated[kind]?.contains(type) == true }

    /// Refuses what it can before the reading.
    /// - Returns: the frame of the map.
    @discardableResult
    static func checkInputs(img: URL, extracts: [URL]) throws -> BBox {
        guard FileTools.exists(img) else { throw RecoveryTrouble.noSuchMap(img) }
        let frame = MapFrame.of(img)
        guard frame.isValid else { throw RecoveryTrouble.noTiles }
        for extract in extracts {
            guard FileTools.exists(extract) else { throw RecoveryTrouble.noSuchExtract(extract) }
            if let box = (try? PBFReader(url: extract).headerBBox()) ?? nil {
                if box.shared(with: frame).isEmpty { throw RecoveryTrouble.extractMissesMap(extract, frame) }
            }
        }
        return frame
    }

    func run() async throws -> RecoveryReport {
        guard let inUse = await CacheUseLock.holdingOff(elevation: false) else { throw CancellationError() }
        defer { withExtendedLifetime(inUse) {} }
        // GCD threads do not see the cancellation of a task.
        let stop = StopFlag()
        return try await withTaskCancellationHandler {
            try await running(stop: stop)
        } onCancel: {
            stop.raise()
        }
    }

    private func theirTyp() -> TypBinary? {
        do {
            return try ImgTyp.decoded(in: img)
        } catch {
            log.warn("the TYP of the map cannot be read: \(ErrorWords.of(error))")
            return nil
        }
    }

    private func running(stop: StopFlag) async throws -> RecoveryReport {
        var report = RecoveryReport()
        let frame = try Self.checkInputs(img: img, extracts: extracts)
        report.frame = frame

        let drawn = DrawnGround(of: img)
        report.drawn = drawn
        let chosen =
            extracts.isEmpty
            ? CachedExtracts(index: RegionIndex.kept()).extracts(drawnOn: drawn)
            : extracts.map { (file: $0, outline: nil) }
        guard !chosen.isEmpty else { throw RecoveryTrouble.noExtracts(frame) }
        report.extracts = chosen.map(\.file)

        let (grounds, holders, wholeFrame) = try ExtractGrounds(
            extracts: chosen,
            frame: frame,
            named: !extracts.isEmpty,
            log: log
        ).measured()
        let share = wholeFrame ? 1 : GroundShares(drawn: drawn).share(on: holders)
        if share < Self.leastShare {
            guard anyGround else { throw RecoveryTrouble.tooLittleGround(share: share) }
            log.warn(
                "the extracts hold \(Int((share * 100).rounded()))% of the map's data and no more can be had:"
                    + " the style is recovered from what they show"
            )
        }
        report.share = share

        log.step("reading the map's elements")
        progress?.move(to: .reading)
        let dump = try ElementDumper(img: img, grounds: grounds, progress: progress).dump()
        guard dump.count > 0 else { throw RecoveryTrouble.noElements }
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
        var coarse = ElementDump()
        do {
            coarse = try ElementDumper(img: img, grounds: grounds, coarserLevels: true).dump()
        } catch let error as ImgReadError {
            log.warn(
                "the zoomed-out levels were not read, only the detailed levels are used:"
                    + " \(error.localizedDescription)"
            )
        }
        let folder = rulesDirectory ?? StyleFolders.base
        let numbers = ObjectNumbers(directory: folder)
        let matcher = RecoveryMatcher(
            dump: dump,
            coarse: coarse,
            frame: frame,
            several: chosen.count > 1,
            numbers: numbers,
            made: ImgHead.made(img),
            stop: stop,
            log: log,
            progress: progress
        )
        for extract in chosen { try await matcher.read(extract.file) }
        let evidence = matcher.finish()
        report.groundTags = matcher.groundTags
        report.ground = matcher.ground
        let claimants = ClaimedBuildingPass.claimingKeys(in: RuleFiles(directory: folder))
        let layer = try TagLedger.tally(
            evidence,
            into: &report,
            claimedBy: claimants,
            numbers: numbers,
            stop: stop
        )
        if let code = layer.code {
            log.append(
                "their 0x\(code.dropFirst()) draws the buildings another rule claims:"
                    + " \(layer.drawn) of \(layer.buildings) identified"
            )
        }
        let typ = theirTyp()
        let typDefined = MapTypCodes.of(typ)

        try Task.checkCancellation()
        progress?.move(to: .deriving)
        let rules = rulesDirectory.map { DefaultRuleBookReader.book(from: $0) } ?? DefaultRuleBookReader.book()
        let look = RecoveredLook(typ: typ, log: log, rulesDirectory: rulesDirectory)
        let mapping = look.mapping(report, zooms: evidence.codes.mapValues(\.resolutions))
        let ported = mapping?.ported() ?? []
        try StyleDerivation(
            evidence: evidence,
            rules: rules,
            typDefined: typDefined,
            typ: look.theirs,
            ported: ported,
            undrawn: UndrawnRules(numbers: mapping?.undrawn ?? [:], rules: RuleCounts(report.ground, numbers)),
            ground: report.groundTags,
            numbers: numbers,
            levels: NumberLevels([dump, coarse], levels: evidence.levels),
            areaPoints: matcher.areaPoints,
            stop: stop
        )
        .derive(into: &report)
        try Task.checkCancellation()
        if lookingForMore, !wholeFrame, share < Self.wholeEnough {
            log.step("looking over the rest of the map for the codes not settled")
            let left = try RecoveryRemainder.read(
                of: img,
                off: grounds,
                outcomes: report.outcomes,
                rules: rules,
                stop: stop
            )
            log.append(
                "\(left.unsettled) of the map's \(left.codes) code(s) are not settled: \(left.tooFew) seen too little,"
                    + " \(left.never) never, \(left.mixed) with witnesses that disagree"
            )
            report.remainder = left
        }
        look.write(ported, into: &report)
        try Task.checkCancellation()
        return report
    }
}
