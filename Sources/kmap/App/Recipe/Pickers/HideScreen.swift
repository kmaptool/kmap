import Foundation

/// The features to leave off the map.
final class HideScreen: Screen {
    private(set) var hidden: Set<String>
    /// The cursor skips the headings.
    var filter = TypedFilter()

    private let onChange: (Set<String>) -> Void

    init(hidden: Set<String>, onChange: @escaping (Set<String>) -> Void) {
        self.hidden = hidden
        self.onChange = onChange
        selectFirst()
    }

    var page: Page {
        Page(
            t("hide on map"),
            subject: filter.isEmpty ? nil : t("filter"),
            keys: [
                Hint(key: filter.isEmpty ? "space" : Glyph.enter, label: t("toggle")),
                Hint(key: "abc", label: t("filter")),
                Hint(key: "^A", label: t("hide all shown")),
                Hint(key: "^N", label: t("show all")),
                Hint(key: "esc", label: t("done"))
            ]
        )
    }

    var rows: [HideRow] { HideRow.all(of: matching) }

    /// By the name in both languages, and by the id in profiles.
    private var matching: [HideableFeature] {
        guard !filter.isEmpty else { return HideableFeatures.all }
        return HideableFeatures.all.filter {
            filter.matches([$0.name, $0.localizedName, $0.id, $0.category, $0.localizedCategory])
        }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        HideView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        let rows = rows
        switch key {
        case .up: step(-1, in: rows)
        case .down: step(1, in: rows)
        case .pageUp: page(-1, in: rows)
        case .pageDown: page(1, in: rows)
        case .home: selectFirst()
        case .end:
            filter.list.selected = 0
            step(-1, in: rows)
        case .enter: toggle(rows)
        case .char(" ") where filter.isEmpty: toggle(rows)
        case .ctrl("a"):
            hidden.formUnion(matching.map(\.id))
            onChange(hidden)
        case .ctrl("n"):
            // Without a filter, also the ids of a newer kmap.
            if filter.isEmpty { hidden.removeAll() } else { hidden.subtract(matching.map(\.id)) }
            onChange(hidden)
        case .backspace, .char, .paste:
            let before = filter.query
            _ = filter.take(key, count: rows.count)
            if filter.query != before { selectFirst() }
        case .esc:
            guard filter.clear() else { return .pop }
            selectFirst()
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func toggle(_ rows: [HideRow]) {
        guard let feature = rows[safe: filter.list.selected]?.feature else { return }
        if hidden.remove(feature.id) == nil { hidden.insert(feature.id) }
        onChange(hidden)
    }

    // MARK: The cursor

    private func selectFirst() {
        let rows = rows
        select(rows.firstIndex { $0.feature != nil } ?? 0, in: rows)
    }

    /// For the first feature of a category its heading is shown too.
    private func select(_ index: Int, in rows: [HideRow]) {
        filter.list.selected = index
        if index > 0, rows[index - 1].feature == nil { filter.list.offset = min(filter.list.offset, index - 1) }
    }

    /// To the next feature, wrapping round at the ends.
    private func step(_ delta: Int, in rows: [HideRow]) {
        var index = filter.list.selected
        for _ in rows {
            index = (index + delta + rows.count) % rows.count
            guard rows[index].feature != nil else { continue }
            select(index, in: rows)
            return
        }
    }

    /// To the first feature past the page, or else to the last one before it.
    private func page(_ direction: Int, in rows: [HideRow]) {
        guard !rows.isEmpty else { return }
        let from = filter.list.selected
        let to = max(0, min(rows.count - 1, from + direction * ListState.pageStep))
        let ahead = stride(from: to, through: direction > 0 ? rows.count - 1 : 0, by: direction)
        let back = stride(from: to, through: from, by: -direction)
        let isFeature = { (index: Int) in rows[index].feature != nil }
        if let index = ahead.first(where: isFeature) ?? back.first(where: isFeature) { select(index, in: rows) }
    }
}
