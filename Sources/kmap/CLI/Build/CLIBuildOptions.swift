import Foundation

/// The options `kmap build` and `kmap profiles` share. Every refusal is collected, and nothing is
/// clamped or swapped for a default.
extension CLI {
    struct BuildOptions {
        let flags: Flags
        var refused: [String] = []

        init(_ flags: Flags) {
            self.flags = flags
            // `--dem=no` would turn the layer on.
            for name in Self.switches.sorted() where flags.value(name) != nil {
                let base = name.hasPrefix("no-") ? String(name.dropFirst(3)) : name
                refused.append("--\(name) takes no value: write --\(base) or --no-\(base)")
            }
            // Written bare, it would read as not written.
            for name in CLI.buildValuedOptions.sorted() where flags.has(name) && flags.value(name) == nil {
                refused.append("--\(name) needs a value: --\(name)=<value>")
            }
        }

        /// Each with its `no-` twin.
        static let switches: Set<String> = {
            let both = [
                "contours", "dem", "summits", "route", "repair-ends", "index", "word-index",
                "house-numbers", "sea", "custom-pois"
            ]
            return Set(both + both.map { "no-" + $0 } + ["lean-index", "keep-work"])
        }()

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
        /// As the help spells `DescriptionCarrier.inName`.
        static let inNameSpelling = "in-name"

        /// `--no-dem` is off, `--dem` on.
        func switched(_ name: String, _ current: Bool) -> Bool {
            if flags.has("no-" + name) { return false }
            if flags.has(name) { return true }
            return current
        }

        /// `--lean-index` is the old spelling of `--no-word-index`.
        func wordIndex(_ current: Bool) -> Bool {
            flags.has("lean-index") ? false : switched("word-index", current)
        }

        mutating func number(_ name: String, in range: ClosedRange<Int>) -> Int? {
            guard let raw = flags.value(name) else { return nil }
            guard let value = Int(raw) else {
                refused.append("--\(name)=\(raw) is not a number")
                return nil
            }
            guard range.contains(value) else {
                refused.append(
                    "--\(name)=\(value) is outside \(range.lowerBound)-\(range.upperBound)"
                )
                return nil
            }
            return value
        }

        /// In any case. Nil where the flag is absent.
        mutating func word<T>(_ name: String, among options: [(id: String, value: T)]) -> T? {
            guard let raw = flags.value(name) else { return nil }
            if let match = options.first(where: { $0.id.caseInsensitiveCompare(raw) == .orderedSame }) {
                return match.value
            }
            refused.append("--\(name)=\(raw) — one of " + options.map(\.id).joined(separator: ", "))
            return nil
        }

        mutating func word(_ name: String, among options: [String]) -> String? {
            word(name, among: options.map { ($0, $0) })
        }

        mutating func repairRadius() -> Double? {
            guard let raw = flags.value("repair-radius") else { return nil }
            guard let value = Double(raw), Self.repairRadiusMetres.contains(value) else {
                refused.append(
                    "--repair-radius=\(raw) wants metres, \(Int(Self.repairRadiusMetres.lowerBound))"
                        + " to \(Int(Self.repairRadiusMetres.upperBound))"
                )
                return nil
            }
            return value
        }

        /// `auto` and 0 leave it to the region. 0 must not reach mkgmap.
        mutating func codePage() -> Int? {
            guard let raw = flags.value("code-page") else { return nil }
            if raw.caseInsensitiveCompare("auto") == .orderedSame || raw == "0" { return 0 }
            if let value = Int(raw), CodePage.mkgmapTakes.contains(value) { return value }
            refused.append(
                "--code-page=\(raw) — 1250 to 1258, 65001 for UTF-8, a DOS page such as 437 or 866,"
                    + " 874, 932, 936, 949, 950, or auto for the region's own"
            )
            return nil
        }

        /// Bare is the phone line. Nil where the flag is absent.
        mutating func descriptions() -> BuildRecipe.DescriptionCarrier? {
            guard flags.has("descriptions") else { return nil }
            guard flags.value("descriptions") != nil else { return .phone }
            let carriers =
                BuildRecipe.DescriptionCarrier.allCases.map { ($0.rawValue, $0) }
                + [(Self.inNameSpelling, BuildRecipe.DescriptionCarrier.inName)]
            return word("descriptions", among: carriers)
        }

        /// `--hide=` is an empty list. Nil where the flag is absent.
        mutating func hidden() -> [String]? {
            guard let asked = flags.value("hide") else { return nil }
            let ids =
                asked.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let unknown = ids.filter { HideableFeatures.feature(id: $0) == nil }
            guard unknown.isEmpty else {
                refused.append(
                    "unknown --hide id(s): \(unknown.joined(separator: ", ")) — see `kmap hideable`"
                )
                return nil
            }
            return ids
        }

        /// Empty is the default. Nil where the flag is absent or refused.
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
            guard let id = flags.value("style") else { return nil }
            if let found = StyleCatalog.find(id, in: catalog.availableStyles()) { return found }
            refused.append("--style=\(id) is not a style kmap can find — see `kmap styles`")
            return nil
        }

        /// By name, among the plans for the ladder. Nil where the flag is absent.
        mutating func zoomPlan(forLadder levelsID: String, in settings: Settings) -> ZoomPlan? {
            let plans =
                [ZoomPlan.builtin(forLevels: levelsID)]
                + settings.zoomPlans.filter { $0.levelsID == levelsID }
            return word("zoom-plan", among: plans.map { ($0.name, $0) })
        }
    }
}
