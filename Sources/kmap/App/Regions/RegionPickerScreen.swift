import Foundation

/// The tree of the Geofabrik regions. The marked ones go to the recipe screen.
final class RegionPickerScreen: Screen {
    let sizes = ExtractSizes()
    /// The region whose parts are listed, nil for the top.
    private(set) var currentID: String?
    var list = ListState()
    private(set) var search = SearchBox()
    private(set) var basket = RegionBasket()
    private(set) var message: String?

    /// The lists above, each with its row and search.
    private var trail: [(id: String?, selected: Int, query: String)] = []
    private var isIndexMissing = false
    private var isRefreshing = false

    var page: Page { Page(t("regions"), subject: search.subject, keys: keys) }

    private var isAtTop: Bool { trail.isEmpty && search.query.isEmpty }

    private var keys: [Hint] {
        if search.open { return search.hints }
        if isIndexMissing {
            return [Hint(key: "r", label: t("try again")), Hint(key: "esc", label: t("back"))]
        }
        if !basket.isEmpty {
            return [
                Hint(key: "↑↓", label: t("move")),
                isAtTop ? Hint(key: "→", label: t("open")) : Hint(key: "→←", label: t("browse")),
                Hint(key: "space", label: t("mark")),
                Hint(key: Glyph.enter, label: t("build %d", basket.count)),
                Hint(key: "c", label: t("clear")),
                Hint(key: "/", label: t("search"))
            ] + (isAtTop ? [Hint(key: "esc", label: t("back"))] : [])
        }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: "→", label: t("open")),
            Hint(key: isAtTop ? "esc" : "←", label: t("back")),
            Hint(key: Glyph.enter, label: t("choose")),
            Hint(key: "space", label: t("mark several")),
            Hint(key: "/", label: t("search"))
        ]
    }

    func tick(_ ctx: AppContext) {
        let regions = ctx.regions
        regions.loadIfNeeded()
        if case .failed = regions.state {
            isIndexMissing = regions.index.regions.isEmpty
        } else {
            isIndexMissing = false
        }
        if isRefreshing { endRefresh(regions) }
        if let region = visibleRegions(regions.index)[safe: list.selected] { sizes.probe(region) }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        RegionPickerView(screen: self, theme: ctx.theme, frame: ctx.frame).draw(into: s, rect: rect, ctx.regions)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if search.open { return search.take(key, list: &list) }
        let index = ctx.regions.index
        let regions = visibleRegions(index)
        if list.navigate(key, count: regions.count) { return .none }

        let selected = regions[safe: list.selected]
        switch key.command {
        case .char(" "):
            guard let selected else { return .none }
            message = basket.toggle(selected, in: index)
            if basket.contains(selected) { sizes.probe(selected) }
            list.move(1, count: regions.count)
        case .char("c"):
            guard !basket.isEmpty else { return .none }
            basket.clear()
            message = nil
        case .char("/"):
            search.open = true
            message = nil
        case .char("r"):
            message = t("refreshing the region index…")
            isRefreshing = true
            ctx.regions.loadIfNeeded(force: true)
        case .right, .char("l"), .tab:
            if let selected, selected.hasChildren { descend(into: selected.id) }
        case .left, .char("h"):
            // At the top only Esc leaves, as the marks are lost with the screen.
            if !search.drop(list: &list) { ascend() }
        case .esc:
            if search.drop(list: &list) || ascend() { return .none }
            return .pop
        case .enter:
            let marked = basket.regions(in: index)
            if !marked.isEmpty {
                message = nil
                return .push(recipe(for: marked, ctx))
            }
            return selected.map { open($0, ctx) } ?? .none
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    func visibleRegions(_ index: RegionIndex) -> [Region] {
        search.query.isEmpty ? index.children(of: currentID) : index.search(search.query)
    }

    // MARK: Commands

    private func open(_ region: Region, _ ctx: AppContext) -> Route {
        if region.pbfURL != nil {
            message = nil
            return .push(recipe(for: [region], ctx))
        }
        if region.hasChildren {
            descend(into: region.id)
        } else {
            message = t("%@ has no downloadable extract", region.name)
        }
        return .none
    }

    private func recipe(for regions: [Region], _ ctx: AppContext) -> Screen {
        RecipeScreen(
            regions: regions,
            index: ctx.regions.index,
            settings: ctx.settings,
            hasSeamPatch: ctx.toolchain.mkgmapIsPatched
        )
    }

    private func descend(into id: String) {
        trail.append((currentID, list.selected, search.query))
        search.query = ""
        currentID = id
        list = ListState()
        message = nil
    }

    /// Back to the same row of the same search.
    /// - Returns: false at the top.
    @discardableResult
    private func ascend() -> Bool {
        guard let outer = trail.popLast() else { return false }
        currentID = outer.id
        search.query = outer.query
        list = ListState()
        list.selected = outer.selected
        message = nil
        return true
    }

    private func endRefresh(_ regions: RegionIndexLoader) {
        switch regions.state {
        case .idle, .loading: return
        case .ready where regions.isFromServer: message = t("the region index is up to date")
        case .ready:
            let day = FileTools.modified(of: Paths.indexCache).map(Fmt.day) ?? "?"
            message = t("Geofabrik did not answer — the region index kept is from %@", day)
        case .failed(let error): message = t("could not refresh the region index: %@", error)
        }
        isRefreshing = false
    }
}
