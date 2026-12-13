import Foundation

/// The options `kmap build` and `kmap profiles` share. A reader answers nil where its flag is
/// absent or refused.
struct BuildOptions {
    static let heapGB = 1...512
    static let memoryGB = 1...4096
    static let connections = 1...PartFiles.maxParts
    static let parts = 1...SplitMode.mostParts
    static let contourInterval = 1...1000
    static let nodesPerTile = 100_000...20_000_000
    static let familyID = BuildRecipe.familyIDRange
    static let overlap = 0...BuildChoices.overlapCeiling
    static let repairRadiusMetres = 0.0...50.0
    static let splitModes = ["fit", "region", "country", "custom"]
    static let outputFormats = OutputFormat.allCases.map(\.rawValue)
    static let inNameSpelling = "in-name"

    let flags: CLIFlags
    var refused: [String] = []

    init(_ flags: CLIFlags) {
        self.flags = flags
        // `--dem=no` would turn the layer on.
        for name in BuildOptionNames.switches.sorted() where flags.value(name) != nil {
            let base = name.hasPrefix("no-") ? String(name.dropFirst(3)) : name
            let spellings = [base, "no-" + base].filter(BuildOptionNames.switches.contains).map { "--" + $0 }
            refused.append("unexpected value for --\(name): write " + spellings.joined(separator: " or "))
        }
        let names = BuildOptionNames.valued.union(BuildOptionNames.valuedOnlyAfterEquals)
        for name in names.sorted()
        where isEmpty(name) || (BuildOptionNames.valued.contains(name) && flags.isBare(name)) {
            refused.append("missing value for --\(name): --\(name)=<value>")
        }
    }

    func switched(_ name: String, _ current: Bool) -> Bool {
        if flags.has("no-" + name) { return false }
        return flags.has(name) || current
    }

    /// `--lean-index` is an alias of `--no-word-index`.
    func wordIndex(_ current: Bool) -> Bool {
        flags.has("lean-index") ? false : switched("word-index", current)
    }

    mutating func number(_ name: String, in range: ClosedRange<Int>) -> Int? {
        guard let raw = given(name) else { return nil }
        guard let value = Int(raw) else {
            refused.append("--\(name)=\(raw) is not a number")
            return nil
        }
        guard range.contains(value) else {
            refused.append("--\(name)=\(value) is outside \(range.lowerBound)-\(range.upperBound)")
            return nil
        }
        return value
    }

    mutating func word<T>(_ name: String, among options: [(id: String, value: T)]) -> T? {
        guard let raw = given(name) else { return nil }
        if let match = options.first(where: { $0.id.caseInsensitiveCompare(raw) == .orderedSame }) {
            return match.value
        }
        refused.append("--\(name)=\(raw) is not one of " + options.map(\.id).joined(separator: ", "))
        return nil
    }

    mutating func word(_ name: String, among options: [String]) -> String? {
        word(name, among: options.map { ($0, $0) })
    }

    /// A value off the grid step is refused, not rounded.
    mutating func overlaps() -> (shape: Int?, land: Int?) {
        let shape = number("overlap", in: Self.overlap)
        let land = number("land-overlap", in: Self.overlap)
        for (name, value) in [("overlap", shape), ("land-overlap", land)] {
            if let refusal = value.flatMap({ BuildChoices.offStep(name, $0) }) { refused.append(refusal) }
        }
        return (shape.map(BuildChoices.sane), land.map(BuildChoices.sane))
    }

    mutating func sources() -> String? {
        guard let raw = given("sources") else { return nil }
        if let refusal = DEMSourceFlag.refusal(of: raw) {
            refused.append(refusal + " — " + DEMSources.knownIDsSaid)
            return nil
        }
        return CopernicusDEM.canonicalSourceList(raw)
    }

    mutating func repairRadius() -> Double? {
        guard let raw = given("repair-radius") else { return nil }
        guard let value = Double(raw), Self.repairRadiusMetres.contains(value) else {
            refused.append(
                "--repair-radius=\(raw) is not a number of metres from \(Int(Self.repairRadiusMetres.lowerBound))"
                    + " to \(Int(Self.repairRadiusMetres.upperBound))"
            )
            return nil
        }
        return value
    }

    /// 0 and `auto`: the code page of the region.
    mutating func codePage() -> Int? {
        guard let raw = given("code-page") else { return nil }
        if raw.caseInsensitiveCompare("auto") == .orderedSame || raw == "0" { return 0 }
        if let value = Int(raw), CodePage.mkgmapTakes.contains(value) { return value }
        refused.append(
            "--code-page=\(raw) — 1250 to 1258, 65001 for UTF-8, a DOS page such as 437 or 866,"
                + " 874, 932, 936, 949, 950, or auto for the region's own"
        )
        return nil
    }

    mutating func descriptions() -> BuildRecipe.DescriptionCarrier? {
        guard flags.has("descriptions") else { return nil }
        guard flags.value("descriptions") != nil else { return .phone }
        let carriers =
            BuildRecipe.DescriptionCarrier.allCases.map { ($0.rawValue, $0) }
            + [(Self.inNameSpelling, BuildRecipe.DescriptionCarrier.inName)]
        return word("descriptions", among: carriers)
    }

    mutating func hidden() -> [String]? {
        guard let asked = flags.value("hide") else { return nil }
        let ids =
            asked.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let unknown = ids.filter { HideableFeatures.feature(id: $0) == nil }
        guard unknown.isEmpty else {
            refused.append("--hide: id not found: \(unknown.joined(separator: ", ")) — see `kmap hideable`")
            return nil
        }
        return ids
    }

    mutating func productName() -> String? {
        guard let raw = flags.value("map-name") else { return nil }
        let name = BuildRecipe.storedProductName(raw)
        if let refusal = BuildRecipe.productNameRefusal(name) {
            refused.append("--map-name \(refusal)")
            return nil
        }
        return name
    }

    mutating func style(in catalog: StyleCatalog) -> MapStyle? {
        guard let id = given("style") else { return nil }
        if let found = StyleCatalog.find(id, in: catalog.availableStyles()) { return found }
        refused.append("style not found: \(id) — see `kmap styles`")
        return nil
    }

    mutating func zoomPlan(forLadder levelsID: String, in settings: Settings) -> ZoomPlan? {
        let plans = [ZoomPlan.builtin(forLevels: levelsID)] + settings.zoomPlans.filter { $0.levelsID == levelsID }
        return word("zoom-plan", among: plans.map { ($0.name, $0) })
    }

    /// Refused in `init`, so its reader skips it.
    private func isEmpty(_ name: String) -> Bool {
        flags.values(name).contains("") && !BuildOptionNames.emptyAllowed.contains(name)
    }

    private func given(_ name: String) -> String? { isEmpty(name) ? nil : flags.value(name) }
}
