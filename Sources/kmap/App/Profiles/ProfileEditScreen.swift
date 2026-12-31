import Foundation

/// Edits a profile on the build form, without the rows of a map.
final class ProfileEditScreen: Screen {
    private let form: RecipeForm
    private let profile: BuildProfile
    /// Nil after a failed save, as the file has others.
    private var opened: BuildChoices?
    /// The key that could not save and leave. Pressed again at once, it leaves without saving.
    private var refusedKey: KeyEvent?

    init(profile: BuildProfile, settings store: SettingsStore, hasSeamPatch: Bool) {
        self.profile = profile
        // The form needs a region.
        let nowhere = Region(id: "", name: "", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        var recipe = BuildRecipe(region: nowhere, style: .placeholder, outputDirectory: store.settings.outputURL)
        let plans = ZoomPlanStore(store).all
        RecipeChoices.apply(profile.choices, to: &recipe, style: nil, regionCodePage: 0, plans: plans)
        form = RecipeForm(
            mode: .profile,
            recipe: recipe,
            askedStyleID: profile.choices.styleID,
            hasSeamPatch: hasSeamPatch
        )
        opened = store.saveFailure == nil ? Self.choices(form) : nil
    }

    var page: Page {
        let leave = form.isModal ? [] : [Hint(key: "esc", label: t("save & back"))]
        return Page(t("profile"), subject: profile.name, keys: form.keys + leave)
    }

    func tick(_ ctx: AppContext) { form.tick(ctx) }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let (formRect, panel) = Layout.split(rect)
        RecipeFormView(form: form, ctx: ctx).draw(into: s, rect: formRect)
        if let panel {
            ProfileEditPanel(name: profile.name, levels: form.recipe.levels, theme: ctx.theme)
                .draw(into: s, rect: panel)
        }
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        RecipeFormView(form: form, ctx: ctx).drawPicker(into: s, rect: Layout.split(rect).form)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        let isRepeated = refusedKey == key
        refusedKey = nil
        switch key {
        case .ctrl("c"): return save(ctx) || isRepeated ? .quit : refuse(key)
        case .esc where !form.isModal: return save(ctx) || isRepeated ? .pop : refuse(key)
        default: break
        }
        switch form.handle(key, ctx: ctx) {
        case .none, .profileChosen: return .none
        case .route(let route): return route
        case .commit: return save(ctx) ? .pop : .none
        }
    }

    func mayQuit(_ ctx: AppContext) -> Bool {
        if case .quit = handle(.ctrl("c"), ctx: ctx) { return true }
        return false
    }

    private static func choices(_ form: RecipeForm) -> BuildChoices {
        var choices = RecipeChoices.of(form.recipe)
        choices.styleID = form.savedStyleID
        return choices
    }

    private func refuse(_ key: KeyEvent) -> Route {
        refusedKey = key
        form.message = (form.message ?? "") + " — " + t("press it again to leave without saving")
        return .none
    }

    private func save(_ ctx: AppContext) -> Bool {
        let edit = ChoicesEdit(old: opened, new: Self.choices(form))
        guard !edit.isEmpty, case .failure(let error) = ProfileStore(ctx.settings).save(edit, of: profile) else {
            return true
        }
        opened = nil
        form.message = Notice.unsaved(error)
        return false
    }
}
