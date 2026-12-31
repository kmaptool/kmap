import Foundation

final class ZoomPlansScreen: Screen {
    private(set) var plans: [ZoomPlan] = []
    var list = ListState()
    private(set) var naming: ZoomPlanNaming?
    private(set) var name = TextPrompt()
    /// The plan to delete, while the question is open.
    private(set) var deleting: DeletionQuestion<ZoomPlan>?
    private(set) var notice = Notice()

    var page: Page { Page(t("zoom plans"), keys: keys) }

    private var keys: [Hint] {
        if let deleting { return deleting.hints }
        if naming != nil {
            return [Hint(key: Glyph.enter, label: t("accept")), Hint(key: "esc", label: t("cancel"))]
        }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: Glyph.enter, label: t("open")),
            Hint(key: "c", label: t("copy")),
            Hint(key: "r", label: t("rename")),
            Hint(key: "d", label: t("delete")),
            Hint(key: "esc", label: t("back"))
        ]
    }

    func tick(_ ctx: AppContext) { plans = ZoomPlanStore(ctx.settings).all }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        ZoomPlansView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, plan) = deleting.take(key) {
            if answer == .yes { delete(plan, ctx) }
            return answer == .quit ? .quit : .none
        }
        if let naming { return type(key, for: naming, ctx) }

        if list.navigate(key, count: plans.count) { return .none }
        let selected = plans[safe: list.selected]
        switch key.command {
        case .enter: return selected.map { .push(ZoomPlanEditScreen(plan: $0, settings: ctx.settings)) } ?? .none
        case .char("c"):
            if let selected { ask(for: .copy(selected), ZoomPlanStore(ctx.settings).uniqueName(selected.shownName)) }
        case .char("r"):
            if let selected, isEditable(selected) { ask(for: .rename(selected), selected.name) }
        case .char("d"):
            if let selected, isEditable(selected) { deleting = DeletionQuestion(subject: selected) }
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func isEditable(_ plan: ZoomPlan) -> Bool {
        if plan.isBuiltin {
            notice.say(t("%@ ships with kmap — press c to copy it", plan.shownName), error: true)
        }
        return !plan.isBuiltin
    }

    // MARK: The name

    private func ask(for naming: ZoomPlanNaming, _ suggestion: String) {
        self.naming = naming
        name.text = suggestion
        notice.clear()
    }

    private func type(_ key: KeyEvent, for naming: ZoomPlanNaming, _ ctx: AppContext) -> Route {
        switch name.handle(key) {
        case .typing: return .none
        case .quit: return .quit
        case .cancelled:
            self.naming = nil
            return .none
        case .accepted(let wanted):
            self.naming = nil
            return accept(wanted, for: naming, ctx)
        }
    }

    private func accept(_ wanted: String, for naming: ZoomPlanNaming, _ ctx: AppContext) -> Route {
        let store = ZoomPlanStore(ctx.settings)
        switch naming {
        case .copy(let source):
            let made = store.copy(source, named: wanted.isEmpty ? source.shownName : wanted)
            reload(store, selecting: made.id)
            if notice.sayUnsaved(ctx.settings) { return .none }
            return .push(ZoomPlanEditScreen(plan: made, settings: ctx.settings))
        case .rename(let plan):
            guard !wanted.isEmpty else { return .none }
            store.rename(plan.id, to: wanted)
            reload(store, selecting: plan.id)
            if !notice.sayUnsaved(ctx.settings), store.plan(plan.id) == nil { sayGone(plan) }
        }
        return .none
    }

    // MARK: Deletion

    private func delete(_ plan: ZoomPlan, _ ctx: AppContext) {
        let store = ZoomPlanStore(ctx.settings)
        let isDeleted = store.delete(plan.id)
        reload(store)
        guard isDeleted else {
            sayGone(plan)
            return
        }
        if !notice.sayUnsaved(ctx.settings) {
            notice.say(t("deleted %@ — any profile using it goes back to what ships", plan.shownName))
        }
    }

    private func sayGone(_ plan: ZoomPlan) {
        notice.say(t("%@ is already gone — another kmap deleted it", plan.shownName), error: true)
    }

    private func reload(_ store: ZoomPlanStore, selecting id: String? = nil) {
        plans = store.all
        list.jump(to: plans.firstIndex { $0.id == id } ?? list.selected, count: plans.count)
    }
}
