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
    /// Why there are no outlines, while there are none.
    private(set) var failure: String?

    /// The lists above, each with its search.
    private var trail: [(id: String?, query: String)] = []
    /// The cursor stays on its region when the index changes.
    private var selectedID: String?
    private var seenRevision = 0
    /// The last search, as each frame and each key need its result.
    private var found: (query: String, revision: Int, regions: [Region])?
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
        ] + (failure == nil ? [] : [Hint(key: "r", label: t("try again"))])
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
        failure = Self.failure(regions)
        if let region = keepCursor(regions.index)[safe: list.selected] { sizes.probe(region) }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        RegionPickerView(screen: self, theme: ctx.theme, frame: ctx.frame).draw(into: s, rect: rect, ctx.regions)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        // Before the regions, which may get their outlines at any moment.
        let index = ctx.regions.index, hasOutlines = index.hasOutlines
        if index.revision != seenRevision { keepCursor(index) }
        if search.open {
            defer { rememberCursor(index) }
            return search.take(key, list: &list)
        }
        let regions = visibleRegions(index)
        if list.navigate(key, count: regions.count) {
            selectedID = regions[safe: list.selected]?.id
            return .none
        }
        defer { rememberCursor(index) }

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
            if !search.drop(list: &list) { ascend(index) }
        case .esc:
            if search.drop(list: &list) || ascend(index) { return .none }
            return .pop
        case .enter:
            let marked = basket.regions(in: index)
            if !marked.isEmpty { return build(marked, hasOutlines: hasOutlines, ctx) }
            return selected.map { open($0, hasOutlines: hasOutlines, ctx) } ?? .none
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    func visibleRegions(_ index: RegionIndex) -> [Region] {
        let query = search.query, revision = index.revision
        if query.isEmpty { return index.children(of: currentID) }
        if let found, found.query == query, found.revision == revision { return found.regions }
        let regions = index.search(query)
        // Not where the index has changed meanwhile.
        if index.revision == revision { found = (query, revision, regions) }
        return regions
    }

    /// Finds the region of the cursor in a changed index, or remembers it.
    /// - Returns: the visible regions.
    @discardableResult
    private func keepCursor(_ index: RegionIndex) -> [Region] {
        let revision = index.revision, regions = visibleRegions(index)
        // Changed in between: the next frame does it.
        guard index.revision == revision else { return regions }
        if revision != seenRevision, let at = regions.firstIndex(where: { $0.id == selectedID }) {
            list.jump(to: at, count: regions.count)
        }
        seenRevision = revision
        selectedID = regions[safe: list.selected]?.id
        return regions
    }

    private func rememberCursor(_ index: RegionIndex) {
        if index.revision == seenRevision { keepCursor(index) }
    }

    private static func failure(_ regions: RegionIndexLoader) -> String? {
        guard case .failed(let error) = regions.state, !regions.index.hasOutlines else { return nil }
        return t("could not refresh the region index: %@", error)
    }

    // MARK: Commands

    private func open(_ region: Region, hasOutlines: Bool, _ ctx: AppContext) -> Route {
        if region.pbfURL != nil { return build([region], hasOutlines: hasOutlines, ctx) }
        if region.hasChildren {
            descend(into: region.id)
        } else {
            message = t("%@ has no downloadable extract", region.name)
        }
        return .none
    }

    /// The build form, which needs the outlines. Without them it is refused until the download ends.
    private func build(_ regions: [Region], hasOutlines: Bool, _ ctx: AppContext) -> Route {
        guard hasOutlines else {
            message = t("the region outlines are still loading — wait and press ⏎ again")
            isRefreshing = true
            if case .failed = ctx.regions.state { ctx.regions.loadIfNeeded(force: true) }
            return .none
        }
        message = nil
        return .push(
            RecipeScreen(
                regions: regions,
                index: ctx.regions.index,
                settings: ctx.settings,
                hasSeamPatch: ctx.toolchain.mkgmapIsPatched
            )
        )
    }

    private func descend(into id: String) {
        trail.append((currentID, search.query))
        search.query = ""
        currentID = id
        list = ListState()
        message = nil
    }

    /// Back to the region in the same search.
    /// - Returns: false at the top.
    @discardableResult
    private func ascend(_ index: RegionIndex) -> Bool {
        guard let outer = trail.popLast() else { return false }
        let left = currentID
        currentID = outer.id
        search.query = outer.query
        list = ListState()
        list.selected = visibleRegions(index).firstIndex { $0.id == left } ?? 0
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
