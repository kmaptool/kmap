import Foundation

/// The painting order of the polygons, level 1 first.
final class DrawOrderScreen: Screen {
    private(set) var document: StyleDocument
    private(set) var rows: [DrawOrderRow] = []
    /// The first tag in the rules, by polygon.
    private(set) var tags: [Int: String] = [:]
    var list = ListState()
    /// The level being typed.
    private(set) var level: TextPrompt?
    private(set) var notice = Notice()

    init(document: StyleDocument) {
        self.document = document
        readRows()
    }

    var page: Page { Page(document.style.name, subject: t("draw order"), keys: keys) }

    private var keys: [Hint] {
        if level != nil {
            return [Hint(key: Glyph.enter, label: t("move it there")), Hint(key: "esc", label: t("cancel"))]
        }
        let change = [
            Hint(key: "←→", label: t("a level down / up")), Hint(key: Glyph.enter, label: t("type a level"))
        ]
        return [Hint(key: "↑↓", label: t("move"))]
            + (document.isEditable ? change : [])
            + [Hint(key: "esc", label: t("back"))]
    }

    private var selectedRow: DrawOrderRow? { rows[safe: list.selected] }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        DrawOrderView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if level != nil { return type(key) }
        switch key.command {
        case .up, .char("k"): move(-1)
        case .down, .char("j"): move(1)
        case .pageUp: move(-ListState.pageStep, wrap: false)
        case .pageDown: move(ListState.pageStep, wrap: false)
        case .home:
            list.jump(to: 0, count: rows.count)
            settle(forward: true, wrap: false)
        case .end:
            list.jump(to: rows.count - 1, count: rows.count)
            settle(forward: false, wrap: false)
        case .left: shift(-1)
        case .right: shift(1)
        case .enter: beginTyping()
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    // MARK: The cursor

    private func move(_ delta: Int, wrap: Bool = true) {
        guard !rows.isEmpty else { return }
        list.move(delta, count: rows.count, wrap: wrap)
        settle(forward: delta > 0, wrap: wrap)
    }

    /// From a caption to the next polygon. At an end of the list, wraps round or turns back.
    private func settle(forward: Bool, wrap: Bool = true) {
        guard rows.contains(where: { $0.code != nil }) else { return }
        var step = forward ? 1 : -1
        while selectedRow?.code == nil {
            if !wrap, !rows.indices.contains(list.selected + step) { step = -step }
            list.move(step, count: rows.count, wrap: wrap)
        }
    }

    // MARK: The level

    private func shift(_ delta: Int) {
        if case .polygon(let code, let shown)? = selectedRow { move(code, to: .step(delta, from: shown)) }
    }

    private func beginTyping() {
        guard selectedRow?.code != nil, editableURL() != nil else { return }
        level = TextPrompt()
        notice.clear()
    }

    private func type(_ key: KeyEvent) -> Route {
        switch level?.handle(key) {
        case .typing, nil: break
        case .quit: return .quit
        case .cancelled: level = nil
        case .accepted(let text):
            level = nil
            if let code = selectedRow?.code { move(code, to: .typed(text)) }
        }
        return .none
    }

    // MARK: The file

    /// The file is read again after a refusal too. The cursor stays on the polygon.
    private func move(_ code: Int, to target: DrawOrderTarget) {
        guard let url = editableURL() else { return }
        let shown = selectedRow
        do {
            var wanted = 0
            try TypLibrary.edit(url) { source in
                guard source.section(.polygon, code) != nil || source.drawOrder.contains(where: { $0.code == code })
                else { throw TypEditError.noSuchSection(.polygon, code) }
                wanted = try target.level(for: code, in: source)
                return try DrawOrderEdit.setLevel(in: source, code: code, to: wanted)
            }
            reload()
            select { $0.code == code }
            notice.say(t("%1$@ is now on level %2$d", TypeMeaning.hex(code), wanted))
        } catch {
            reload()
            if !select({ $0 == shown }) { select { $0.code == code } }
            notice.say(error.localizedDescription, error: true)
        }
    }

    private func editableURL() -> URL? {
        do {
            return try document.editableURL()
        } catch {
            notice.say(error.localizedDescription, error: true)
            return nil
        }
    }

    private func reload() {
        document = document.reloaded()
        readRows()
    }

    private func readRows() {
        rows = document.source.map(DrawOrderRow.all) ?? []
        tags = [:]
        for row in document.rows(.polygon) where row.isEmitted { tags[row.code] = row.tags.first }
        // The rows of a changed file may differ.
        list.jump(to: list.selected, count: rows.count)
        settle(forward: true)
    }

    @discardableResult
    private func select(_ isWanted: (DrawOrderRow) -> Bool) -> Bool {
        guard let index = rows.firstIndex(where: isWanted) else { return false }
        list.jump(to: index, count: rows.count)
        return true
    }
}
