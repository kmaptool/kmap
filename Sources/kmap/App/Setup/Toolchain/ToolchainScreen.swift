import Foundation

final class ToolchainScreen: Screen {
    let installs: ToolchainInstalls
    var list = ListState()

    private var refreshed = false
    /// Rows come and go, and the cursor stays with its tool.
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
        ctx.refreshTools(force: !refreshed)
        refreshed = true
        ctx.packs.refresh()
        let tools = ctx.tools
        if let selectedID, let at = tools.firstIndex(where: { $0.id == selectedID }), at != list.selected {
            list.jump(to: at, count: tools.count)
        }
        selectedID = tools[safe: list.selected]?.id
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        let tools = ctx.tools
        defer { selectedID = tools[safe: list.selected]?.id }
        if let question = installs.question { return answer(question, key, ctx) }
        if list.navigate(key, count: tools.count) { return .none }
        let selected = tools[safe: list.selected]
        switch key.command {
        case .char("r"):
            ctx.refreshTools(force: true)
            ctx.packs.refresh(force: true)
            installs.message = t("re-checking…")
        case .char("u"): selected.map { installs.update($0, ctx) }
        case .enter: selected.map { installs.install($0, ctx) }
        case .char("x"): selected.map { installs.remove($0, ctx) }
        case .char("a"): installs.installAllMissing(tools, ctx)
        case .esc:
            guard !installs.queue.isBusy else {
                installs.message = t("still installing: ^C stops everything")
                return .none
            }
            return .pop
        case .ctrl("c"): return stopOrQuit()
        default: break
        }
        return .none
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        ToolchainView(screen: self).render(into: s, rect: rect, ctx: ctx)
    }

    private func answer(_ question: ToolQuestion, _ key: KeyEvent, _ ctx: AppContext) -> Route {
        guard let answer = YesNo.answer(key) else { return .none }
        installs.question = nil
        installs.message = nil
        switch (answer, question) {
        case (.yes, .remove(let id)):
            if let tool = ctx.tools.first(where: { $0.id == id }) { installs.remove(tool, ctx, confirmed: true) }
        case (.yes, .installAsRoot(let id)):
            if let tool = ctx.tools.first(where: { $0.id == id }) { installs.start(tool, ctx) }
        case (.no, _): break
        case (.quit, _): return stopOrQuit()
        }
        return .none
    }

    private func stopOrQuit() -> Route {
        guard installs.queue.isBusy else { return .quit }
        installs.stopAll()
        return .none
    }
}
