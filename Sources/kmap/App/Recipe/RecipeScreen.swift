import Foundation

/// The build form of a new map.
final class RecipeScreen: Screen {
    private let regions: [Region]
    let form: RecipeForm
    private let sizes = ExtractSizes()
    private let cost = ElevationCostProbe()

    init(regions: [Region], index: RegionIndex? = nil, settings store: SettingsStore, hasSeamPatch: Bool) {
        precondition(!regions.isEmpty, "a map needs at least one region")
        self.regions = regions
        let settings = store.settings
        let profile = ProfileStore(store).current
        let codePage = RegionCodePage.suggested(for: regions[0], in: index)

        var recipe = BuildRecipe(
            region: regions[0],
            extraRegions: Array(regions.dropFirst()),
            style: .placeholder,
            // Reserved only by the build.
            familyID: FamilyIDs(store).preview(for: FamilyIDs.key(for: regions)),
            countryOf: index?.countries(of: regions) ?? [:],
            outputDirectory: settings.outputURL,
            workRoot: settings.workURL,
            maxNodesPerTile: settings.maxNodesPerTile,
            heapGB: settings.resolvedHeapGB,
            downloadConnections: settings.downloadConnections
        )
        let plans = ZoomPlanStore(store).all
        RecipeChoices.apply(profile.choices, to: &recipe, style: nil, regionCodePage: codePage, plans: plans)

        form = RecipeForm(
            mode: .build,
            recipe: recipe,
            regionCodePage: codePage,
            askedStyleID: profile.choices.styleID,
            hasSeamPatch: hasSeamPatch,
            plans: plans
        )
        form.profiles = ProfileStore(store).all
        form.currentProfileID = profile.id
    }

    var page: Page {
        Page(
            t("new map"),
            subject: recipe.names.regions,
            keys: form.keys + (form.isModal ? [] : [Hint(key: "esc", label: t("back"))])
        )
    }

    private var recipe: BuildRecipe { form.recipe }

    /// The reason why the recipe cannot be built.
    private var problem: String? {
        if let missing = form.styles.missingID { return t("%@ not found — pick a style", missing) }
        if regions[0].pbfURL == nil { return t("this region has no downloadable extract") }
        return recipe.elevationSourceError?.localizedDescription
    }

    func tick(_ ctx: AppContext) {
        form.tick(ctx)
        // The screens over this one may change them.
        form.profiles = ProfileStore(ctx.settings).all
        regions.forEach(sizes.probe)
        cost.refresh(sources: recipe.needsElevationData ? recipe.demSources : "", regions: regions)
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let (formRect, panel) = Layout.split(rect)
        RecipeFormView(form: form, ctx: ctx).draw(into: s, rect: formRect)
        if let panel {
            RecipeSummaryPanel(form: form, regions: regions, sizes: sizes, cost: cost)
                .draw(into: s, rect: panel, ctx: ctx)
        }
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        RecipeFormView(form: form, ctx: ctx).drawPicker(into: s, rect: Layout.split(rect).form)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        switch key {
        case .ctrl("c"): return .quit
        case .esc where !form.isModal:
            cost.stop()
            return .pop
        default: break
        }
        switch form.handle(key, ctx: ctx) {
        case .none: return .none
        case .route(let route): return leave(by: route)
        case .commit: return leave(by: startBuild(ctx))
        case .profileChosen(let profile):
            use(profile, ctx)
            return .none
        }
    }

    private func use(_ profile: BuildProfile, _ ctx: AppContext) {
        let store = ProfileStore(ctx.settings), stored = store.use(profile.id)
        if case .success(false) = stored {
            form.message = t("%@ is already gone — another kmap deleted it", profile.name)
            return
        }
        // In its current state in the file.
        form.use(store.profile(profile.id) ?? profile, ctx)
        if case .failure(let error) = stored { form.message = Notice.unsaved(error) }
    }

    /// A build or a cleared cache changes the size of the download.
    private func leave(by route: Route) -> Route {
        if case .push = route { cost.forget() }
        return route
    }

    // MARK: The build

    private func startBuild(_ ctx: AppContext) -> Route {
        if let problem {
            form.message = problem
            return .none
        }
        if ctx.toolchain.canBuild { return .push(buildScreen(ctx)) }
        let missing = ToolStatus.missing(in: ctx.tools.list)
        guard !missing.isEmpty else {
            form.message = t("the toolchain is incomplete — open Toolchain to finish setting it up")
            return .none
        }
        return .push(
            SetupScreen(missing: missing) { [weak self] ctx in self.map { .replace($0.buildScreen(ctx)) } ?? .pop }
        )
    }

    private func buildScreen(_ ctx: AppContext) -> Screen {
        let pipeline = BuildPipeline(
            recipe: recipe,
            settings: ctx.settings,
            toolchain: ctx.toolchain,
            showing: .debug
        )
        return BuildScreen(pipeline: pipeline)
    }
}
