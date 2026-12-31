import Foundation

/// The tools and the data packs of kmap.
final class ToolchainScreen: Screen {
    let installs: ToolchainInstalls
    var list = ListState()

    private var isRefreshed = false
    /// The cursor stays on the tool when rows appear or disappear.
    private var selectedID: ToolID?

    init(installer: InstallAction? = nil) { installs = ToolchainInstalls(installer: installer) }

    var page: Page { Page(t("toolchain"), keys: keys) }

    private var keys: [Hint] {
        switch installs.question {
        case .remove: return [Hint(key: "y", label: t("remove")), Hint(key: "n", label: t("keep it"))]
        case .installAsRoot: return [Hint(key: "y", label: t("install")), Hint(key: "n", label: t("cancel"))]
        case nil: break
        }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: Glyph.enter, label: t("install")),
            Hint(key: "u", label: t("update")),
            Hint(key: "a", label: t("install all missing")),
            Hint(key: "x", label: t("remove")),
            Hint(key: "r", label: t("re-check")),
            installs.queue.isBusy ? Hint(key: "^C", label: t("stop")) : Hint(key: "esc", label: t("back"))
        ]
    }

    func tick(_ ctx: AppContext) {
        ctx.tools.refresh(force: !isRefreshed)
        isRefreshed = true
        ctx.packs.refresh()
        installs.tick(ctx)
        keepCursor(on: ctx.tools.list)
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        ToolchainView(screen: self, ctx: ctx).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if installs.question != nil {
            switch YesNo.answer(key) {
            case .yes: installs.answer(true, ctx)
            case .no: installs.answer(false, ctx)
            case .quit:
                installs.answer(false, ctx)
                return stopOrQuit()
            case nil: break
            }
            return .none
        }
        // The rows may have changed since the last frame.
        let tools = ctx.tools.list, seenID = selectedID
        keepCursor(on: tools)
        if list.navigate(key, count: tools.count) {
            selectedID = tools[safe: list.selected]?.id
            return .none
        }
        let selected = tools.first { $0.id == seenID ?? selectedID }
        switch key.command {
        case .enter: selected.map { installs.install($0, ctx) }
        case .char("u"): selected.map { installs.update($0, ctx) }
        case .char("x"): selected.map { installs.askToRemove($0, ctx) }
        case .char("a"): installs.installAllMissing(ctx)
        case .char("r"):
            ctx.tools.refresh(force: true)
            ctx.packs.refresh(force: true)
            installs.say(t("re-checking…"), while: { ctx.tools.isOutOfDate || ctx.packs.isRunning })
        case .esc:
            guard installs.queue.isBusy else { return .pop }
            let queue = installs.queue
            installs.say(t("still installing: ^C stops everything"), while: { queue.isBusy })
        case .ctrl("c"): return stopOrQuit()
        default: break
        }
        return .none
    }

    private func keepCursor(on tools: [ToolStatus]) {
        if let selectedID, let at = tools.firstIndex(where: { $0.id == selectedID }), at != list.selected {
            list.jump(to: at, count: tools.count)
        }
        selectedID = tools[safe: list.selected]?.id
    }

    private func stopOrQuit() -> Route {
        guard installs.queue.isBusy else { return .quit }
        installs.stopAll()
        return .none
    }
}
