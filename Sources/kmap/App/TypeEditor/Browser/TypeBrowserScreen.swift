import Foundation

/// Every type code of a style, with its meaning in the rules and its look in the TYP.
final class TypeBrowserScreen: Screen {
    private(set) var document: StyleDocument
    private(set) var kind: MapElementKind
    var list = ListState()
    private(set) var search = SearchBox()
    /// For the labels of the TYP, not the interface.
    private(set) var russian = true
    /// Closed at first, as it takes a third of the rows.
    private(set) var showsDetail = false
    private(set) var removing: Question<StyleTypeRow>?
    private(set) var notice = Notice()

    /// The open folds, by the first code.
    private var unfolded: Set<Int> = []
    private var cachedRows: [StyleTypeRow]?

    init(document: StyleDocument, kind: MapElementKind = .point) {
        self.document = document
        self.kind = kind
    }

    var page: Page { Page("\(document.style.name) · \(kind.plural)", subject: search.subject, keys: keys) }

    private var keys: [Hint] {
        if let removing { return removing.footerHints }
        if search.open { return search.hints }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: Glyph.enter, label: document.isEditable ? t("change") : t("inspect")),
            Hint(key: "←→", label: t("points/lines/polygons")),
            Hint(key: "a", label: t("add a section")),
            Hint(key: "d", label: t("delete the section")),
            Hint(key: "x", label: t("reassign a rule")),
            Hint(key: "l", label: russian ? t("english") : t("russian")),
            Hint(key: "p", label: showsDetail ? t("hide the preview") : t("preview")),
            Hint(key: "/", label: t("search")),
            Hint(key: "esc", label: t("back"))
        ]
    }

    /// Cached until the kind or the file changes.
    var rows: [StyleTypeRow] {
        if let cachedRows { return cachedRows }
        let rows = document.rows(kind)
        cachedRows = rows
        return rows
    }

    /// The rows that match the search. Without one, runs of free codes are folded.
    var folding: TypeRowFolding {
        let query = search.query.lowercased()
        guard !query.isEmpty else { return TypeRowFolding.fold(rows, kind: kind, expanded: unfolded) }
        let found = rows.filter { row in
            row.hex.contains(query)
                || row.name(preferringRussian: russian).lowercased().contains(query)
                || row.section?.englishLabel?.lowercased().contains(query) == true
                || row.tags.contains { $0.lowercased().contains(query) }
        }
        return TypeRowFolding(rows: found, spans: [:])
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        TypeBrowserView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        removing?.render(into: s, rect: rect, theme: ctx.theme)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, row) = removing.take(key) {
            if answer == .confirmed { removeSection(of: row) }
            return .none
        }
        if search.open { return search.take(key, list: &list) }

        let folding = folding
        if list.navigate(key, count: folding.rows.count) { return .none }
        switch key.command {
        case .left: step(-1)
        case .right, .tab: step(1)
        case .char("/"):
            search.open = true
            notice.clear()
        case .char("l"): russian.toggle()
        case .char("p"): showsDetail.toggle()
        case .enter, .char("a"), .char("d"), .char("x"):
            guard let row = folding.rows[safe: list.selected] else { return .none }
            if folding.spans[row.code] != nil {
                unfolded.insert(row.code)
                return .none
            }
            return act(on: row, key.command)
        case .esc: return search.drop(list: &list) ? .none : .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    /// The search stays.
    private func step(_ delta: Int) {
        let kinds = MapElementKind.allCases
        guard let index = kinds.firstIndex(of: kind) else { return }
        kind = kinds[(index + delta + kinds.count) % kinds.count]
        list = ListState()
        unfolded = []
        cachedRows = nil
    }

    // MARK: The commands on a row

    private func act(on row: StyleTypeRow, _ key: KeyEvent) -> Route {
        switch key {
        case .enter:
            guard row.isStyled else {
                notice.say(t("this TYP has no section for %@ — press a to add one", row.hex), error: true)
                return .none
            }
            return .push(editor(of: row))
        case .char("a"): return addSection(for: row)
        case .char("d"):
            askToRemoveSection(of: row)
            return .none
        default: return .push(reassignment(of: row))
        }
    }

    private func editor(of row: StyleTypeRow) -> Screen {
        TypeEditScreen(style: document.style, kind: kind, code: row.code) { [weak self] in self?.reload() }
    }

    /// Changes the rules, not the TYP. A free code gets another feature.
    private func reassignment(of row: StyleTypeRow) -> Screen {
        let reload: () -> Void = { [weak self] in self?.reload() }
        return row.isEmitted
            ? ReassignScreen(document: document, kind: kind, code: row.code, onReassigned: reload)
            : ReassignScreen(document: document, kind: kind, bindingTo: row.code, onReassigned: reload)
    }

    private func addSection(for row: StyleTypeRow) -> Route {
        guard !row.isStyled else {
            notice.say(t("%@ already has a section — press ⏎ to change it", row.hex), error: true)
            return .none
        }
        guard canEdit() else { return .none }
        let isAdded = edit(saying: t("added a section for %@ — magenta until you draw it", row.hex)) {
            try TypSectionEdit.addSection(in: $0, kind: kind, code: row.code, label: row.tags.first)
        }
        return isAdded ? .push(editor(of: row)) : .none
    }

    private func askToRemoveSection(of row: StyleTypeRow) {
        guard let section = row.section else {
            notice.say(t("this TYP has no section for %@ — press a to add one", row.hex), error: true)
            return
        }
        guard canEdit() else { return }
        removing = Question(dialog: TypeSectionRemoval.dialog(for: row, section, russian: russian), subject: row)
    }

    private func removeSection(of row: StyleTypeRow) {
        let seen = document.source?.text(kind, row.code)
        edit(saying: t("section for %@ deleted — the device will draw this type its own way", row.hex)) { source in
            // The question was about the old section.
            guard source.text(kind, row.code) == seen else {
                throw TypLibraryError.changed(document.sourceURL?.lastPathComponent ?? "")
            }
            return try TypSectionEdit.removeSection(in: source, kind: kind, code: row.code)
        }
    }

    private func canEdit() -> Bool {
        if !document.isEditable { notice.say(TypLibraryError.readOnly.localizedDescription, error: true) }
        return document.isEditable
    }

    /// The file is read again after a refusal too.
    @discardableResult
    private func edit(saying said: String, _ change: (TypSource) throws -> String) -> Bool {
        guard let url = document.sourceURL else { return false }
        do {
            try TypLibrary.edit(url, change)
            reload()
            notice.say(said)
            return true
        } catch {
            reload()
            notice.say(error.localizedDescription, error: true)
            return false
        }
    }

    /// The cursor stays on its code, also when the free codes around it merge into 1 run.
    private func reload() {
        let code = folding.rows[safe: list.selected]?.code
        document = document.reloaded()
        cachedRows = nil
        let rows = folding.rows
        if let code { list.jump(to: rows.lastIndex { $0.code <= code } ?? 0, count: rows.count) }
    }
}
