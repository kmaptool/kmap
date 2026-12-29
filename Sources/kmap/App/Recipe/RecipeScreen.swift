import Foundation

final class RecipeScreen: Screen {
    private let regions: [Region]
    private let form: RecipeForm
    private let sizes = ExtractSizes()
    private let cost = ElevationCostProbe()

    convenience init(region: Region, index: RegionIndex? = nil, settings: SettingsStore, hasSeamPatch: Bool) {
        self.init(regions: [region], index: index, settings: settings, hasSeamPatch: hasSeamPatch)
    }

    init(regions: [Region], index: RegionIndex? = nil, settings store: SettingsStore, hasSeamPatch: Bool) {
        precondition(!regions.isEmpty, "a map needs at least one region")
        self.regions = regions
        let region = regions[0]
        let settings = store.settings
        let profile = ProfileStore(store).current
        let regionCodePage = RegionCodePage.suggested(for: region, in: index)

        var recipe = BuildRecipe(
            region: region,
            extraRegions: Array(regions.dropFirst()),
            style: .standIn,
            // Shown, not taken: a form left without building keeps no id.
            familyID: FamilyIDs(store).preview(for: FamilyIDs.key(for: regions)),
            countryOf: index?.countries(of: regions) ?? [:],
            outputDirectory: settings.outputURL,
            workRoot: settings.workURL,
            maxNodesPerTile: settings.maxNodesPerTile,
            heapGB: settings.resolvedHeapGB,
            downloadConnections: settings.downloadConnections
        )
        RecipeChoices.apply(
            profile.choices,
            to: &recipe,
            style: nil,
            regionCodePage: regionCodePage,
            plans: ZoomPlanStore(store).all
        )

        form = RecipeForm(
            mode: .build,
            recipe: recipe,
            regionCodePage: regionCodePage,
            askedStyleID: profile.choices.styleID,
            hasSeamPatch: hasSeamPatch
        )
        form.profiles = ProfileStore(store).all
        form.currentProfileID = profile.id
    }

    var page: Page { Page(t("new map"), subject: form.recipe.names.regions, keys: keys) }

    private var keys: [Hint] {
        var hints = form.keys
        if !form.isPicking && !form.isEditingText { hints.append(Hint(key: "esc", label: t("back"))) }
        return hints
    }

    private var region: Region { regions[0] }
    private var recipe: BuildRecipe { form.recipe }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        // ^C acts in every state, Esc only with nothing open.
        switch key {
        case .ctrl("c"): return .quit
        case .esc where !form.isPicking && !form.isEditingText:
            cost.stop()
            return .pop
        default: break
        }
        switch form.handle(key, ctx: ctx) {
        case .none: return .none
        case .route(let route): return left(route)
        case .commit: return left(startBuild(ctx))
        case .profileChosen(let id):
            ProfileStore(ctx.settings).use(id)
            return .none
        }
    }

    func tick(_ ctx: AppContext) {
        form.tick(ctx)
        // Other screens change them while this one is on the stack.
        form.profiles = ProfileStore(ctx.settings).all
        for region in regions { sizes.probe(region) }
        cost.refresh(sources: recipe.needsElevationData ? recipe.demSources : "", regions: regions)
    }

    func openPicker(_ field: RecipeForm.Field, _ ctx: AppContext) {
        form.openPicker(field, ctx)
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        form.renderOverlay(into: s, rect: Layout.split(rect).form, ctx: ctx)
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let (formRect, panel) = Layout.split(rect)
        form.render(into: s, rect: formRect, ctx: ctx)
        if let panel {
            RecipeSummaryPanel(form: form, regions: regions, sizes: sizes, cost: cost).draw(
                into: s,
                rect: panel,
                ctx: ctx
            )
        }
    }

    /// A build or a cleared cache changes what is still to fetch.
    private func left(_ route: Route) -> Route {
        if case .push = route { cost.forget() }
        return route
    }

    private func startBuild(_ ctx: AppContext) -> Route {
        if let missing = form.missingStyleID {
            form.message = t("%@ not found — pick a style", missing)
            return .none
        }
        guard region.pbfURL != nil else {
            form.message = t("this region has no downloadable extract")
            return .none
        }
        if let error = recipe.elevationSourceError {
            form.message = error.localizedDescription
            return .none
        }
        // A new install has no Java and no mkgmap: they are offered, and then the build.
        guard ctx.toolchain.canBuild else {
            let missing = ToolStatus.missing(in: ctx.tools)
            guard !missing.isEmpty else {
                form.message = t("the toolchain is incomplete — open Toolchain to finish setting it up")
                return .none
            }
            return .push(
                SetupScreen(missing: missing) { [weak self] ctx in
                    guard let self else { return .pop }
                    return .replace(self.buildScreen(ctx))
                }
            )
        }
        return .push(buildScreen(ctx))
    }

    private func buildScreen(_ ctx: AppContext) -> BuildScreen {
        BuildScreen(
            pipeline: BuildPipeline(
                recipe: recipe,
                settings: ctx.settings,
                toolchain: ctx.toolchain,
                showing: .debug
            )
        )
    }
}
