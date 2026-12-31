import Foundation

/// The build form of the recipe screen and of the profile editor.
@MainActor
final class RecipeForm {
    let mode: RecipeFormMode
    var recipe: BuildRecipe
    let regionCodePage: Int
    private(set) var styles: RecipeStyles
    var profiles: [BuildProfile] = []
    /// With the plan of the profile.
    var plans: [ZoomPlan]
    var currentProfileID = ""

    var list = ListState()
    var scroll = 0
    private(set) var entry: RecipeTextEntry?
    private(set) var picker: RecipePicker?
    var message: String?

    /// The overlap rows need the patch of mkgmap.
    private let hasSeamPatch: Bool

    init(
        mode: RecipeFormMode,
        recipe: BuildRecipe,
        regionCodePage: Int = 0,
        askedStyleID: String? = nil,
        hasSeamPatch: Bool = false,
        plans: [ZoomPlan] = ZoomPlan.builtins
    ) {
        self.mode = mode
        self.hasSeamPatch = hasSeamPatch
        self.plans = plans
        self.recipe = recipe
        self.regionCodePage = regionCodePage
        styles = RecipeStyles(wantedID: askedStyleID)
    }

    var fields: [RecipeField] {
        RecipeField.allCases.filter { field in
            mode.has(field) && (hasSeamPatch || field != .overlap && field != .landOverlap)
        }
    }

    var selectedField: RecipeField? { fields[safe: list.selected] }

    /// Esc then closes the list or the text, not the screen.
    var isModal: Bool { picker != nil || entry != nil }

    var keys: [Hint] {
        if let entry { return entry.hints }
        if picker != nil { return Widgets.optionListHints }
        return [
            Hint(key: "↑↓", label: t("field")),
            Hint(key: "←→", label: t("change")),
            Hint(key: Glyph.enter, label: mode == .build ? t("open · build") : t("open · save"))
        ]
    }

    var currentProfile: BuildProfile? {
        profiles.first { $0.id == currentProfileID } ?? profiles.first
    }

    var savedStyleID: String { styles.wantedID ?? recipe.style.id }

    var isModified: Bool {
        guard let profile = currentProfile else { return false }
        return !RecipeChoices.match(
            recipe,
            profile.choices,
            regionCodePage: regionCodePage,
            askedStyleID: savedStyleID,
            plans: plans
        )
    }

    func tick(_ ctx: AppContext) {
        // The screens over the form may change them.
        plans = ZoomPlanStore(ctx.settings).all
        // A plan of another ladder is of no use to the recipe.
        if let now = plans.first(where: { $0.id == recipe.zoomPlan.id }), now.levelsID == recipe.zoomPlan.levelsID {
            recipe.zoomPlan = now
        }
        loadStyles(ctx)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> RecipeFormOutcome {
        if let entry {
            type(key, into: entry)
            return .none
        }
        if picker != nil { return pick(key, ctx) }

        if list.navigate(key, count: fields.count) { return .none }
        guard let field = selectedField else { return .none }
        switch key.command {
        case .tab: list.move(1, count: fields.count)
        case .left, .char("h"): return adjust(field, by: -1, ctx)
        case .right, .char("l"), .char(" "): return adjust(field, by: 1, ctx)
        case .enter: return open(field, ctx)
        default: break
        }
        return .none
    }

    func use(_ profile: BuildProfile, _ ctx: AppContext) {
        currentProfileID = profile.id
        styles.wantedID = profile.choices.styleID
        loadStyles(ctx)
        plans = ZoomPlanStore(ctx.settings).all
        RecipeChoices.apply(
            profile.choices,
            to: &recipe,
            style: StyleCatalog.find(profile.choices.styleID, in: styles.all),
            regionCodePage: regionCodePage,
            plans: plans
        )
        message = nil
    }

    /// Whether another row makes this one irrelevant.
    func isInert(_ field: RecipeField) -> Bool {
        switch field {
        case .interval: !recipe.contours
        case .fixSummits: !recipe.demLayer
        case .demSource: !recipe.needsElevationData
        case .healRoads: !recipe.routable
        // They are only for the address search.
        case .houseNumbers: !recipe.searchIndex
        // A folder is not split.
        case .splitMode: !recipe.format.writesCardFiles
        case .parts: !recipe.format.writesCardFiles || recipe.splitMode.fileCount == 0
        default: false
        }
    }

    // MARK: The rows

    private func open(_ field: RecipeField, _ ctx: AppContext) -> RecipeFormOutcome {
        switch field {
        case .build, .save: return .commit
        case .output:
            entry = RecipeTextEntry(field: field, text: recipe.outputDirectory.path)
            message = nil
        case .productName:
            entry = RecipeTextEntry(field: field, text: recipe.names.product)
            message = nil
        case .hide:
            return .route(.push(HideScreen(hidden: recipe.hidden) { [weak self] in self?.hide($0) }))
        case .style:
            loadStyles(ctx)
            return .route(
                .push(StylePickerScreen(styles: styles.all, current: recipe.style) { [weak self] in self?.choose($0) })
            )
        // Without plans, opens the screen where they are made.
        case .zoomPlan where ctx.settings.settings.zoomPlans.isEmpty: return .route(.push(ZoomPlansScreen()))
        default:
            // A single profile is listed too, as choosing it drops the changes of the map.
            if let choice = choice(for: field, ctx), choice.options.count > 1 || field == .profile {
                picker = RecipePicker(field: field, options: choice.options, at: choice.current ?? 0)
            } else {
                return adjust(field, by: 1, ctx)
            }
        }
        return .none
    }

    private func adjust(_ field: RecipeField, by delta: Int, _ ctx: AppContext) -> RecipeFormOutcome {
        message = nil
        switch field {
        case .profile where isModified:
            message = t("this map has changes of its own — ⏎ picks a profile and drops them")
        case .style:
            loadStyles(ctx)
            if let next = styles.next(to: recipe.style, by: delta) { choose(next) }
        case .familyID:
            recipe.familyID = FamilyID.stepped(recipe.familyID, by: delta)
        default:
            guard let choice = choice(for: field, ctx), !choice.options.isEmpty else { break }
            let count = choice.options.count
            // From an unlisted value to the first or the last one.
            let current = choice.current ?? (delta > 0 ? -1 : 0)
            return choice.choose(((current + delta) % count + count) % count)
        }
        return .none
    }

    private func pick(_ key: KeyEvent, _ ctx: AppContext) -> RecipeFormOutcome {
        guard var open = picker, !open.options.isEmpty else {
            picker = nil
            return .none
        }
        switch OptionListKeys.take(key, at: &open.at, count: open.options.count) {
        case .moved: picker = open
        case .choose:
            picker = nil
            // Choosing the current profile drops the changes of the map.
            let isReset = open.field == .profile && isModified
            guard let choice = choice(for: open.field, ctx), choice.options.indices.contains(open.at),
                open.at != choice.current || isReset
            else { break }
            message = nil
            return choice.choose(open.at)
        case .close: picker = nil
        case .quit: return .route(.quit)
        case nil: break
        }
        return .none
    }

    private func choice(for field: RecipeField, _ ctx: AppContext) -> RecipeFormChoice? {
        RecipeFormChoices(form: self, ctx: ctx).choice(for: field)
    }

    private func loadStyles(_ ctx: AppContext) { styles.loadIfNeeded(ctx, choosing: &recipe.style) }

    private func choose(_ style: MapStyle) {
        recipe.style = style
        styles.wantedID = style.id
        message = nil
    }

    private func hide(_ features: Set<String>) {
        recipe.hidden = features
        message = nil
    }

    // MARK: The typed text

    private func type(_ key: KeyEvent, into entry: RecipeTextEntry) {
        var entry = entry
        switch entry.take(key) {
        case .typing(let refusal):
            message = refusal ?? message
            self.entry = entry
        case .accepted:
            message = entry.write(to: &recipe)
            self.entry = nil
        case .cancelled:
            message = nil
            self.entry = nil
        }
    }
}
