import Foundation

struct RuleFit: BuildStep {
    let context: BuildContext
    let typ: TypAugment.Result?

    private var ownCopy: URL? {
        let ours = workDirectory.standardizedFileURL.path + "/"
        guard let typ = typ?.url, typ.pathExtension.lowercased() == "txt",
            typ.standardizedFileURL.path.hasPrefix(ours),
            typ.standardizedFileURL != recipe.style.typURL?.standardizedFileURL
        else { return nil }
        return typ
    }

    /// - Returns: the fitted snapshot, or the style itself if none could be taken.
    func rules() throws -> URL? {
        guard let shared = recipe.style.styleDirectory, FileTools.exists(shared) else { return nil }
        // mkgmap reads the style while it runs, and the shared one may be swapped.
        let mine = StyleSnapshot(context: context).folder
        guard FileTools.exists(mine) || (try? SharedStyles().snapshot(shared, to: mine)) != nil else { return shared }
        let rules = RuleFiles(directory: mine)
        let moved = try RepairMarkMove(moves: typ?.moved ?? [:]).apply(to: rules)
        if moved > 0 { log.append("\(moved) repair rule(s) moved with their mark") }
        try fit(rules)
        return mine
    }

    func fit(_ rules: RuleFiles) throws {
        let source = MapPalette.source(of: recipe.style)
        // Unpainted, the receiver draws its own marker.
        if source?.section(.point, FerrataEndPass.code) == nil {
            try FerrataEndRemoval().apply(to: rules)
        }
        // The fallback first: what neither number paints goes quiet. A user's folder keeps its
        // numbers.
        let ownFolder = if case .customDirectory = recipe.style.origin { true } else { false }
        if !ownFolder || source != nil {
            try OldNumberFallback(palette: source).apply(to: rules, log: log)
        }
        if let source { try quieten(rules, to: source) }
        try FerrataAsPath(painted: source?.drawn(.line) ?? []).apply(to: rules)
        let twinned = try roadTwins(in: rules)
        if twinned.rules > 0 { log.append("\(twinned.rules) road rule(s) drawn by a plain twin the cursor picks") }
        // An untwinned road would show under the via ferrata.
        try FerrataAsPath(twinned: twinned.roads).apply(to: rules)
    }

    /// Twins only the roads the TYP copy draws.
    /// - Returns: the rules split, and the road numbers the TYP copy now leaves to a twin.
    func roadTwins(in rules: RuleFiles) throws -> (rules: Int, roads: Set<Int>) {
        guard let typ = ownCopy else { return (0, []) }
        var roads: Set<Int> = []
        let split = try RoadTwins(
            finest: recipe.levels.finest,
            borrowing: StylePort.twinBorrowing(in: typ)
        ).apply(to: rules) { found, taken in
            let twins = TypAugment.twinRoads(in: typ, roads: found, taken: taken)
            roads = Set(twins.keys)
            return twins
        }
        return (split, split > 0 ? roads : [])
    }

    /// A TYP not made for kmap's numbers leaves the rest to the receiver on purpose.
    private func quieten(_ rules: RuleFiles, to source: TypSource) throws {
        guard
            source.lines.contains(where: {
                $0.trimmingCharacters(in: .whitespaces).hasSuffix(StylePort.forOurNumbers)
            })
        else { return }
        let quiet = try PaletteFilter(palette: source, chosen: Self.handPicked()).apply(to: rules, log: log)
        // A rule that could not be silenced is painted clear.
        guard let copy = ownCopy, let lines = quiet.left[.line], !lines.isEmpty else { return }
        guard let cleared = TypAugment.paintClear(lines: lines, in: copy) else {
            log.warn("the TYP copy could not be written: the receiver draws \(lines.count) line(s) its own way")
            return
        }
        if cleared > 0 { log.append("\(cleared) line(s) painted clear: this palette draws nothing there") }
    }

    private static func handPicked() -> [MapElementKind: Set<Int>] {
        var out: [MapElementKind: Set<Int>] = [:]
        for entry in RuleReassignments.entries() {
            guard let kind = MapElementKind.allCases.first(where: { $0.ruleFile == entry.file }) else { continue }
            for code in entry.new.compactMap({ RuleText.code(of: $0, kind: kind) }) {
                out[kind, default: []].insert(code)
            }
        }
        return out
    }
}
