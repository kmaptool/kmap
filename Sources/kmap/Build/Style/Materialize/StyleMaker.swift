import Foundation

/// The rules a style is compiled from: mkgmap's own with kmap's passes, the choices of the build
/// and the sheets.
struct StyleMaker {
    let toolchain: Toolchain
    private let shared = SharedStyles()

    init(toolchain: Toolchain) { self.toolchain = toolchain }

    static func choicesNotApplied(_ choices: StyleChoices) -> [String] {
        [
            (!choices.hidden.isEmpty, "hidden features"), (choices.zoom.plan.movesAnything, "the zoom plan"),
            (choices.descriptions != .off, "descriptions"), (choices.cyrillic, "Russian labels")
        ].filter(\.0).map(\.1)
    }

    /// Makes the rules where they are missing or of other choices.
    func prepare(
        _ style: MapStyle,
        choices: StyleChoices = StyleChoices(),
        log: Log,
        runner: ProcessRunner
    ) async throws {
        if let palette = ShippedPalette.with(id: style.id) { try shared.locked { try palette.writeTyp() } }
        if case .customDirectory = style.origin {
            let ignored = Self.choicesNotApplied(choices)
            if !ignored.isEmpty {
                log.warn(
                    "\(style.name) is your own rule folder, compiled as it is — not applied: \(ignored.joined(separator: ", "))"
                )
            }
            return
        }
        guard let folder = style.styleDirectory else { return }
        try await makeBase(choices, log: log, runner: runner)
        if folder != StyleFolders.base, let sheet = try sheet(of: style) {
            try await makeRecovered(folder, sheet: sheet, choices: choices, log: log, runner: runner)
        }
    }

    /// Nil for the user's own rules.
    func marker(of style: MapStyle, choices: StyleChoices) -> String? {
        if style.styleDirectory == StyleFolders.base { return StyleIdentity.base(choices) }
        return (try? sheet(of: style)).flatMap { $0 }.map { StyleIdentity.recovered(choices, sheet: $0) }
    }

    @discardableResult
    func snapshot(_ folder: URL, to copy: URL, expecting marker: String? = nil) throws -> Bool {
        try shared.snapshot(folder, to: copy, expecting: marker)
    }

    /// As a build without choices draws them, for `recover`. The caller removes the folder.
    func neutralRules(log: Log, runner: ProcessRunner) async throws -> URL {
        let folder = StyleFolders.staging(for: "neutral")
        do {
            try await makeRules(in: folder, choices: StyleChoices(), log: log, runner: runner)
            try RulePasses.apply(RulePasses.choices(StyleChoices()), to: RuleFiles(directory: folder), log: log)
        } catch {
            FileTools.removeIfPresent(folder)
            throw error
        }
        return folder
    }

    /// Nothing is hidden or translated yet.
    private func makeRules(in folder: URL, choices: StyleChoices, log: Log, runner: ProcessRunner) async throws {
        try await StockStyle(toolchain: toolchain).unpack(into: folder, log: log, runner: runner)
        let files = RuleFiles(directory: folder)
        try RulePasses.apply(RulePasses.additions(StyleWords(cyrillic: choices.cyrillic)), to: files, log: log)
        try files.write(StyleAssets.styleInfo, to: "info")

        let redirects = try SubstitutionApply(StyleAssets.iconRedirects).apply(to: files)
        if redirects.applied > 0 { log.append("\(redirects.applied) icon redirect(s) applied") }
        for miss in redirects.missed { log.warn("icon redirect did not match this mkgmap's style — \(miss)") }
        // After the redirects, which write the line it looks for.
        try FerrataGradePass().apply(to: files, log: log)
        try DescriptionPass(carrier: choices.descriptions, cyrillic: choices.cyrillic).apply(to: files, log: log)
    }

    /// Nil where the style has none of its own.
    private func sheet(of style: MapStyle) throws -> RecoveredSheet? {
        guard case .importedTYP = style.origin, let folder = style.styleDirectory, StyleFolders.isRecovered(folder),
            let url = style.typURL.flatMap({ TypKeptFiles.sheet(of: $0) })
        else { return nil }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw StyleError.sheetUnreadable(PathText.display(url))
        }
        return RecoveredSheet(text: text, typ: MapPalette.source(of: style))
    }

    private func makeBase(_ choices: StyleChoices, log: Log, runner: ProcessRunner) async throws {
        shared.removeAbandoned()
        let marker = StyleIdentity.base(choices)
        if shared.holds(StyleFolders.base, marker: marker), FileTools.exists(HideableCatalogue.url) { return }

        // The lock cannot be held while mkgmap's archive is unpacked.
        let build = StyleFolders.staging(for: "base")
        defer { FileTools.removeIfPresent(build) }
        try await makeRules(in: build, choices: choices, log: log, runner: runner)
        let listed = HideableCatalogue.record(pointsAt: build.appendingPathComponent("points"))
        if listed > 0 { log.append("\(listed) hideable feature(s) catalogued from this style") }
        let files = RuleFiles(directory: build)
        try RulePasses.apply(RulePasses.choices(choices), to: files, log: log)
        try finish(files, choices: choices, log: log)
        try shared.install(build, as: StyleFolders.base, marker: marker)
        log.ok("base rule set ready at \(PathText.display(StyleFolders.base))")
    }

    /// The sheet goes after the choices, which find whole rules, and before the labels, whose
    /// English text it quotes.
    private func makeRecovered(
        _ folder: URL,
        sheet: RecoveredSheet,
        choices: StyleChoices,
        log: Log,
        runner: ProcessRunner
    ) async throws {
        let marker = StyleIdentity.recovered(choices, sheet: sheet)
        if shared.holds(folder, marker: marker) { return }
        let build = StyleFolders.staging(for: "recovered")
        defer { FileTools.removeIfPresent(build) }
        try await makeRules(in: build, choices: choices, log: log, runner: runner)
        let files = RuleFiles(directory: build)
        try RulePasses.apply(RulePasses.choices(choices), to: files, log: log)
        let result = try SubstitutionApply(sheet.text, marking: RuleReassignment.sheetMark).apply(to: files)
        let fitted = try ZoomBandFit(choices.zoom.levels, pictures: sheet.pictures).apply(to: files)
        if fitted > 0 { log.append("\(fitted) zoom band(s) fitted onto this build's ladder") }
        try finish(files, choices: choices, log: log)
        try shared.install(build, as: folder, marker: marker)

        log.ok("recovered rule set ready — \(result.applied) reassignment(s) applied")
        if result.hidden > 0 {
            log.append("\(result.hidden) reassignment(s) aimed at rules this build hides — nothing to retarget")
        }
        for miss in result.missed { log.warn("recovered reassignment did not match this mkgmap's style — \(miss)") }
    }

    /// The labels, and the user's reassignments over finished rules.
    private func finish(_ files: RuleFiles, choices: StyleChoices, log: Log) throws {
        try RulePasses.apply(RulePasses.labels(choices), to: files, log: log)
        let moved: String
        do { moved = try RuleReassignments.readable() } catch {
            log.warn("your type reassignments are not applied — \(error.localizedDescription)")
            return
        }
        guard !SubstitutionSheet.parse(moved).isEmpty else { return }
        let mine = try SubstitutionApply(moved).apply(to: files)
        if mine.applied > 0 { log.ok("\(mine.applied) of your type reassignment(s) applied") }
        for miss in mine.missed { log.warn("your reassignment did not match this mkgmap's style — \(miss)") }
    }
}
