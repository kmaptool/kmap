import Foundation

final class MainMenuScreen: Screen {
    private(set) var list = ListState()

    var page: Page {
        Page(
            t("menu"),
            keys: [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("select")),
                Hint(key: "q", label: t("quit"))
            ]
        )
    }

    func tick(_ ctx: AppContext) {
        ctx.regions.loadIfNeeded()
        ctx.tools.refresh()
        ctx.storage.refresh(at: ctx.frame)
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        MainMenuView(items: MainMenuItem.all, selected: list.selected).draw(into: s, rect: rect, ctx: ctx)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        let items = MainMenuItem.all
        if list.navigate(key, count: items.count) { return .none }
        switch key.command {
        // Not Esc, as 1 press too many on the way back would close kmap.
        case .char("q"), .ctrl("c"): return .quit
        case .enter: return items[safe: list.selected].map { .push($0.open()) } ?? .none
        case .char(let typed):
            guard let index = items.firstIndex(where: { $0.key == String(typed) }) else { return .none }
            list.jump(to: index, count: items.count)
            return .push(items[index].open())
        default: return .none
        }
    }
}
