import Foundation

/// The build form: the rows, their values, and what the arrows and Enter do to them. Shared by the
/// build screen and the profile editor; `Mode` selects the rows and what the button commits.
@MainActor
final class RecipeForm {
    enum Mode {
        /// A map about to be built: the profile row, the family id, the folder, and Build.
        case build
        /// A profile being edited: without those rows, and Save.
        case profile
    }

    /// What the screen has to act on itself.
    enum Outcome {
        case none
        case route(Route)
        /// Build, or Save.
        case commit
        /// A different profile was chosen; the form has already applied it.
        case profileChosen(String)
    }

    let intervals = [5, 10, 20, 25, 50]
    private let codePages = [CodePage.westernEuropean, CodePage.cyrillic, CodePage.centralEuropean, CodePage.utf8]

    let mode: Mode
    /// Whether the compiler can draw past a tile frame; the overlap rows need it.
    let hasSeamPatch: Bool
    var recipe: BuildRecipe
    /// What the region asks for where a profile leaves the code page open. Zero in
    /// profile mode.
    let regionCodePage: Int

    /// Offered at the top in build mode, in the order shown.
    var profiles: [BuildProfile] = []
    var currentProfileID = ""

    var list = ListState()
    /// The first form row on screen, in rows the fields take with their gaps.
    var scroll = 0
    private(set) var styleChoices: [MapStyle] = []
    private(set) var scanningStyles = false
    /// The style asked for, kept while the disk scan is still finding it.
    private(set) var wantedStyleID: String?
    /// Refreshed as the form draws; `value(for:)` has no context to ask with.
    var madePlanCount = 0
    var message: String?
    /// The row whose text is being typed: the folder or the map name.
    var editing: Field?
    var draft = ""
    var frame = 0
    /// The list a field opens on Enter; picking applies through the same `Choice` the arrows steps.
    var picking: (field: Field, options: [String], at: Int)?
    /// Where each field was last drawn, so its list opens against it.
    var fieldRows: [Field: Int] = [:]

    init(
        mode: Mode,
        recipe: BuildRecipe,
        regionCodePage: Int = 0,
        askedStyleID: String? = nil,
        hasSeamPatch: Bool = false
    ) {
        self.mode = mode
        self.hasSeamPatch = hasSeamPatch
        self.recipe = recipe
        self.regionCodePage = regionCodePage
        self.wantedStyleID = askedStyleID
    }

    /// The rows on offer, in the order drawn.
    var fields: [Field] {
        switch mode {
        case .build:
            return Field.allCases.filter { $0 != .save && shows($0) }
        case .profile:
            return Field.allCases.filter {
                $0 != .profile && $0 != .familyID && $0 != .output && $0 != .build && shows($0)
            }
        }
    }

    private func shows(_ field: Field) -> Bool {
        switch field {
        case .overlap, .landOverlap: return hasSeamPatch
        default: return true
        }
    }

    var isPicking: Bool { picking != nil }
    var isEditingText: Bool { editing != nil }

    var keys: [Hint] {
        if let editing {
            var hints = [Hint(key: Glyph.enter, label: t("accept"))]
            if editing == .output, FilePicker.isAvailable { hints.append(Hint(key: "^O", label: t("browse"))) }
            hints.append(Hint(key: "esc", label: t("cancel")))
            return hints
        }
        if picking != nil { return Widgets.optionListHints }
        return [
            Hint(key: "↑↓", label: t("field")),
            Hint(key: "←→", label: t("change")),
            Hint(key: Glyph.enter, label: mode == .build ? t("open · build") : t("open · save"))
        ]
    }

    // MARK: The profile at the top

    var selectedField: Field? { fields[safe: list.selected] }

    var currentProfile: BuildProfile? {
        profiles.first { $0.id == currentProfileID } ?? profiles.first
    }

    /// The style asked for where the finished scan found none of that id.
    var missingStyleID: String? {
        guard !scanningStyles, !styleChoices.isEmpty, let wantedStyleID,
            StyleCatalog.find(wantedStyleID, in: styleChoices) == nil
        else { return nil }
        return wantedStyleID
    }

    /// The style to save: the one asked for, kept while it is still being looked for or
    /// not found, rather than the stand-in shown.
    var savedStyleID: String { wantedStyleID ?? recipe.style.id }

    /// Whether the form has moved away from the profile it was filled in from.
    var isModified: Bool {
        guard let profile = currentProfile else { return false }
        return !recipe.matches(
            profile.choices,
            regionCodePage: regionCodePage,
            askedStyleID: wantedStyleID ?? recipe.style.id
        )
    }

    /// Fills the form in from a profile, leaving the map's own things alone.
    func use(_ profile: BuildProfile, _ ctx: AppContext) {
        currentProfileID = profile.id
        wantedStyleID = profile.choices.styleID
        refreshStyles(ctx)
        recipe.apply(
            profile.choices,
            style: StyleCatalog.find(profile.choices.styleID, in: styleChoices),
            regionCodePage: regionCodePage,
            plans: ctx.settings.zoomPlans
        )
        message = nil
    }

    // MARK: Input

    func handle(_ key: KeyEvent, ctx: AppContext) -> Outcome {
        if editing == .output { return handleOutput(key) }
        if editing == .productName { return handleProductName(key) }
        if picking != nil { return handlePicking(key, ctx) }

        let fields = self.fields
        if list.navigate(key, count: fields.count) { return .none }
        switch key.command {
        case .tab: list.move(1, count: fields.count)
        case .left, .char("h"): return adjust(fields[safe: list.selected], by: -1, ctx)
        case .right, .char("l"), .char(" "): return adjust(fields[safe: list.selected], by: 1, ctx)
        case .enter:
            guard let field = fields[safe: list.selected] else { return .none }
            return open(field, ctx)
        default: break
        }
        return .none
    }

    private func handleOutput(_ key: KeyEvent) -> Outcome {
        switch key {
        case .ctrl("o"):
            if let chosen = FilePicker.choose(
                .directory,
                startingAt: Paths.expand(draft),
                prompt: t("Output folder")
            ) {
                draft = chosen.nativePath
            }
        case .enter, .esc:
            if key == .enter, !draft.trimmingCharacters(in: .whitespaces).isEmpty {
                recipe.outputDirectory = Paths.expand(draft)
            }
            editing = nil
        case .backspace: if !draft.isEmpty { draft.removeLast() }
        case .char(let c): draft.append(c)
        case .paste(let text): draft += text.replacingOccurrences(of: "\n", with: "")
        default: break
        }
        return .none
    }

    /// Typing the map name: a character the name cannot hold is not taken, and the
    /// message says why.
    private func handleProductName(_ key: KeyEvent) -> Outcome {
        func take(_ text: String) {
            for c in text {
                guard BuildRecipe.isProductNameCharacter(c) else {
                    message = t(
                        "allowed in a map name: Latin letters, digits, spaces and %@",
                        BuildRecipe.spacedSigns
                    )
                    continue
                }
                guard draft.count < BuildRecipe.productNameLimit else {
                    message = t("a map name is at most %d characters long", BuildRecipe.productNameLimit)
                    return
                }
                draft.append(c)
            }
        }
        switch key {
        case .enter:
            // Emptied, the row is the default again.
            let name = BuildRecipe.storedProductName(draft)
            if BuildRecipe.isProductName(name) {
                recipe.productName = name
                message = nil
            } else {
                message = t("a map name needs a letter or a digit")
            }
            editing = nil
        case .esc:
            editing = nil
            message = nil
        case .backspace: if !draft.isEmpty { draft.removeLast() }
        case .char(let c): take(String(c))
        // A copied line ends in a line break, which is no part of the name.
        case .paste(let text): take(text.filter { !$0.isNewline })
        default: break
        }
        return .none
    }

    private func handlePicking(_ key: KeyEvent, _ ctx: AppContext) -> Outcome {
        guard var open = picking, !open.options.isEmpty else {
            picking = nil
            return .none
        }
        switch OptionListKeys.take(key, at: &open.at, count: open.options.count) {
        case .moved: picking = open
        case .choose:
            picking = nil
            // Picking the current profile again over this map's changes goes back to it.
            let reapplies = open.field == .profile && isModified
            if let choice = choice(for: open.field, ctx), open.at != choice.current || reapplies,
                open.at < choice.options.count
            {
                return choice.choose(open.at)
            }
        case .close: picking = nil
        case .quit: return .route(.quit)
        case nil: break
        }
        return .none
    }

    /// Enter: start the build, open the row's own screen, or open the list it cycles.
    private func open(_ field: Field, _ ctx: AppContext) -> Outcome {
        switch field {
        case .build, .save:
            return .commit
        case .output:
            editing = .output
            draft = recipe.outputDirectory.path
            return .none
        case .productName:
            editing = .productName
            draft = recipe.shownProductName
            message = nil
            return .none
        case .hide:
            return .route(
                .push(
                    HideScreen(hidden: recipe.hidden) { [weak self] picked in
                        self?.recipe.hidden = picked
                    }
                )
            )
        case .style:
            // A screen of its own: TYPs found inside maps make the list too long to cycle.
            refreshStyles(ctx)
            return .route(
                .push(
                    StylePickerScreen(styles: styleChoices, current: recipe.style) { [weak self] picked in
                        self?.recipe.style = picked
                        self?.wantedStyleID = picked.id
                    }
                )
            )
        case .zoomPlan where ctx.settings.settings.zoomPlans.isEmpty:
            // Only the plans that ship: Enter opens where one of the user's is made.
            return .route(.push(ZoomPlansScreen()))
        default:
            // The profile list opens for 1 profile too: picking it is how the map's own
            // changes are dropped.
            if let choice = choice(for: field, ctx), choice.listable, !choice.options.isEmpty,
                choice.options.count > 1 || field == .profile
            {
                picking = (field, choice.options, choice.current)
                return .none
            }
            return adjust(field, by: 1, ctx)
        }
    }

    private func adjust(_ field: Field?, by delta: Int, _ ctx: AppContext) -> Outcome {
        guard let field else { return .none }
        message = nil
        switch field {
        case .profile where isModified:
            // An arrow would drop this map's own changes unasked: the list, on Enter, is
            // the deliberate way.
            message = t("this map has changes of its own — ⏎ picks a profile and drops them")
            return .none
        case .style:
            // Not a `Choice`: styles arrive as the scan finds them.
            refreshStyles(ctx)
            guard !styleChoices.isEmpty else { return .none }
            let at = styleChoices.firstIndex { $0.id == recipe.style.id } ?? 0
            let count = styleChoices.count
            recipe.style = styleChoices[((at + delta) % count + count) % count]
            wantedStyleID = recipe.style.id
            return .none
        case .familyID:
            let range = BuildRecipe.familyIDRange
            var next = recipe.familyID + delta
            // Stepped over, not onto: a reserved id is mkgmap's own default.
            if BuildRecipe.reservedFamilyIDs.contains(next) { next += delta > 0 ? 1 : -1 }
            recipe.familyID = max(range.lowerBound, min(range.upperBound, next))
            return .none
        case .hide, .output, .productName, .build, .save:
            return .none
        default:
            guard let choice = choice(for: field, ctx), !choice.options.isEmpty else { return .none }
            let count = choice.options.count
            return choice.choose(((choice.current + delta) % count + count) % count)
        }
    }

    /// The elevation sources on offer.
    var sourceChoices: [String] {
        var choices = [
            BuildRecipe.recommendedDEMSources, "copernicus1", "copernicus3", "fabdem1,copernicus1,copernicus3",
            "gedtm1,copernicus1,copernicus3", "view1,view3", "view1", "view3"
        ]
        // A profile's own list stays offered.
        if !choices.contains(recipe.demSources) { choices.append(recipe.demSources) }
        return choices
    }

    /// Profile mode adds 0, meaning the region decides.
    var codePageChoices: [Int] {
        mode == .profile ? [0] + codePages : codePages
    }

    static func codePageLabel(_ page: Int) -> String {
        page == 0
            ? t("by region") + "  ·  " + t("1251 for Cyrillic names, 1252 for the rest")
            : alphabet(page).map { "\(page)  ·  " + $0 } ?? "\(page)"
    }

    /// Nil for a page the form does not offer, set from the command line.
    static func alphabet(_ page: Int) -> String? {
        switch page {
        case CodePage.westernEuropean: return t("western Europe")
        case CodePage.cyrillic: return t("Cyrillic")
        case CodePage.centralEuropean: return t("central Europe")
        case CodePage.utf8: return t("Unicode")
        default: return nil
        }
    }

    /// Whatever the catalogue offers now: only the built-ins while the scan runs, which
    /// is enough to show the screen and to build with.
    private func refreshStyles(_ ctx: AppContext) {
        guard styleChoices.isEmpty || scanningStyles else { return }
        if wantedStyleID == nil { wantedStyleID = ctx.settings.settings.defaultStyleID }

        let (list, scanning) = ctx.styles.styles()
        scanningStyles = scanning
        guard !list.isEmpty else { return }
        styleChoices = list

        if let wantedStyleID, let preferred = StyleCatalog.find(wantedStyleID, in: list) {
            recipe.style = preferred
        } else if !list.contains(where: { $0.id == recipe.style.id }) {
            recipe.style = list[0]
        }
    }

    func tick(_ ctx: AppContext) {
        frame &+= 1
        refreshStyles(ctx)
    }
}
