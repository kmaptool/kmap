import Foundation

/// Every type code of a style, with its meaning from the rules and its drawing from the TYP.
final class TypeBrowserScreen: Screen {
    var page: Page {
        Page("\(document.style.name) · \(kind.plural)", subject: search.subject, keys: keys)
    }

    private var keys: [Hint] {
        if let asking { return asking.footerHints }
        if search.open { return search.hints }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: Glyph.enter, label: document.isEditable ? t("change") : t("inspect")),
            Hint(key: "←→", label: t("points/lines/polygons")),
            Hint(key: "a", label: t("add a section")),
            Hint(key: "d", label: t("delete the section")),
            Hint(key: "x", label: t("reassign a rule")),
            Hint(key: "l", label: russian ? t("english") : t("russian")),
            Hint(key: "p", label: showingDetail ? t("hide the preview") : t("preview")),
            Hint(key: "/", label: t("search")),
            Hint(key: "esc", label: t("back"))
        ]
    }

    var document: StyleDocument
    var kind: MapElementKind
    var list = ListState()
    var search = SearchPrompt()
    /// The language of a section's labels, not of the interface.
    var russian = true
    var notice = Notice()
    /// Closed at first, as it takes a third of the rows.
    var showingDetail = false
    var asking: Question<StyleTypeRow>?
    /// Folds opened, by the first code of the run.
    var expandedFolds: Set<Int> = []

    /// Rebuilt only when the kind changes.
    private var cachedRows: [StyleTypeRow] = []
    private var cachedKind: MapElementKind?

    init(document: StyleDocument, kind: MapElementKind = .point) {
        self.document = document
        self.kind = kind
    }

    var rows: [StyleTypeRow] {
        if cachedKind != kind {
            cachedRows = document.rows(kind)
            cachedKind = kind
        }
        return cachedRows
    }

    /// Searched, or with runs of anonymous codes folded.
    var folding: TypeRowFolding {
        guard search.query.isEmpty else {
            let q = search.query.lowercased()
            return TypeRowFolding(
                rows: rows.filter { row in
                    row.hex.contains(q)
                        || row.name(preferringRussian: russian).lowercased().contains(q)
                        || row.section?.englishLabel?.lowercased().contains(q) == true
                        || row.tags.contains { $0.lowercased().contains(q) }
                },
                spans: [:]
            )
        }
        return TypeRowFolding.fold(rows, kind: kind, expanded: expandedFolds)
    }

    var visible: [StyleTypeRow] { folding.rows }
    var selectedRow: StyleTypeRow? { visible[safe: list.selected] }

    /// - Returns: whether the row was a fold.
    private func unfoldIfFolded() -> Bool {
        guard let row = selectedRow, folding.spans[row.code] != nil else { return false }
        expandedFolds.insert(row.code)
        return true
    }

    // MARK: Input

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, row) = asking.take(key) {
            if answer == .confirmed { removeSection(row) }
            return .none
        }
        if search.open { return search.take(key, list: &list) }

        let count = visible.count
        if list.navigate(key, count: count) { return .none }
        switch key {
        case .left: step(-1)
        case .right, .tab: step(1)
        case .enter:
            if unfoldIfFolded() { return .none }
            guard let row = selectedRow else { return .none }
            guard row.isStyled else {
                notice.say(t("this TYP has no section for %@ — press a to add one", row.hex), error: true)
                return .none
            }
            return .push(editor(for: row))
        case .char(let typed):
            return command(Keys.latin(typed), ctx)
        case .esc:
            if search.drop(list: &list) { return .none }
            return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    /// By the place of the key, so that it works in a non-Latin layout.
    private func command(_ letter: Character?, _ ctx: AppContext) -> Route {
        switch letter {
        case "/":
            search.open = true
            notice.clear()
        case "a":
            if unfoldIfFolded() { return .none }
            return addSection(ctx)
        case "d":
            if unfoldIfFolded() { return .none }
            askToRemoveSection()
        case "x":
            if unfoldIfFolded() { return .none }
            return reassign()
        case "l": russian.toggle()
        case "p": showingDetail.toggle()
        default: break
        }
        return .none
    }

    func editor(for row: StyleTypeRow) -> TypeEditScreen {
        TypeEditScreen(style: document.style, kind: kind, code: row.code) { [weak self] in self?.reload() }
    }

    /// In the rules, not in the TYP. On a free code a feature is bound to it.
    private func reassign() -> Route {
        guard let row = selectedRow else { return .none }
        let reloaded: () -> Void = { [weak self] in self?.reload() }
        guard row.isEmitted else {
            return .push(ReassignScreen(document: document, kind: kind, bindingTo: row.code, onReassigned: reloaded))
        }
        return .push(ReassignScreen(document: document, kind: kind, code: row.code, onReassigned: reloaded))
    }

    func reload() {
        document = document.reloaded()
        cachedKind = nil
    }

    /// The search filter stays.
    private func step(_ delta: Int) {
        let kinds = MapElementKind.allCases
        guard let index = kinds.firstIndex(of: kind) else { return }
        kind = kinds[(index + delta + kinds.count) % kinds.count]
        list = ListState()
    }
}
