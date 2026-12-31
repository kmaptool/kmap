import Foundation

/// The maps in the output folder.
final class LibraryScreen: Screen {
    private(set) var maps: [BuiltMap] = []
    var list = ListState()
    /// The map to delete, while the question is open.
    private(set) var deleting: DeletionQuestion<BuiltMap>?
    private(set) var notice = Notice()

    private var isScanned = false

    var page: Page { Page(t("library"), keys: keys) }

    private var keys: [Hint] {
        if let deleting { return deleting.hints }
        return [Hint(key: "↑↓", label: t("move"))]
            + (FileReveal.isAvailable ? [Hint(key: "o", label: FileReveal.label())] : [])
            + [
                Hint(key: "d", label: t("delete")),
                Hint(key: "r", label: t("rescan")),
                Hint(key: "esc", label: t("back"))
            ]
    }

    func tick(_ ctx: AppContext) {
        if !isScanned { rescan(ctx) }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        LibraryView(screen: self, theme: ctx.theme, root: ctx.settings.settings.outputURL).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, map) = deleting.take(key) {
            switch answer {
            case .yes: delete(map, ctx)
            case .no: notice.clear()
            case .quit: return .quit
            case nil: break
            }
            return .none
        }
        if list.navigate(key, count: maps.count) { return .none }
        switch key.command {
        case .char("r"):
            rescan(ctx)
            notice.say(tn("%d map(s)", maps.count))
        case .char("o"):
            guard let map = maps[safe: list.selected] else { return .none }
            if Reveal.show(map.url) {
                notice.say(t("revealed %@", map.url.lastPathComponent))
            } else {
                notice.say(t("no file manager to show %@ in", PathText.display(map.url)), error: true)
            }
        case .char("d"):
            guard let map = maps[safe: list.selected] else { return .none }
            deleting = DeletionQuestion(subject: map)
            notice.say(t("delete %@? it cannot be undone  (y/n)", map.url.lastPathComponent), error: true)
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func delete(_ map: BuiltMap, _ ctx: AppContext) {
        do {
            try map.delete()
            notice.say(t("deleted"))
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
        rescan(ctx)
    }

    private func rescan(_ ctx: AppContext) {
        isScanned = true
        maps = BuiltMap.all(under: ctx.settings.settings.outputURL)
    }
}
