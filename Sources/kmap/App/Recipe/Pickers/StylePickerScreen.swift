import Foundation

final class StylePickerScreen: Screen {
    let styles: [MapStyle]
    let current: MapStyle
    var filter = TypedFilter()

    private let onPick: (MapStyle) -> Void

    init(styles: [MapStyle], current: MapStyle, onPick: @escaping (MapStyle) -> Void) {
        self.styles = styles
        self.current = current
        self.onPick = onPick
        filter.list.selected = styles.firstIndex { $0.id == current.id } ?? 0
    }

    var page: Page {
        Page(
            t("choose a style"),
            subject: filter.isEmpty ? nil : t("search"),
            keys: [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("choose")),
                Hint(key: "abc", label: t("filter")),
                Hint(key: "esc", label: t("cancel"))
            ]
        )
    }

    var matching: [MapStyle] {
        filter.isEmpty ? styles : styles.filter { filter.matches([$0.name, $0.id, t($0.summary)]) }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        StylePickerView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        let matching = matching
        if filter.take(key, count: matching.count) { return .none }
        switch key {
        case .enter:
            guard let style = matching[safe: filter.list.selected] else { return .none }
            onPick(style)
            return .pop
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: return .none
        }
    }
}
