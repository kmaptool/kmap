import Foundation

/// A zoom plan: its set of levels, and the levels of each kind of feature.
final class ZoomPlanEditScreen: Screen {
    private(set) var plan: ZoomPlan
    /// The levels in the rules. Nil until read, and for another set of levels.
    private(set) var survey: ZoomSurvey?
    var list = ListState()
    var families = ListState()
    private(set) var column = 0
    /// The position in the open list of the sets of levels.
    private(set) var picking: Int?
    private(set) var changingLadder: Question<LevelsProfile>?
    private(set) var message: String?

    private let settings: SettingsStore

    init(plan: ZoomPlan, settings: SettingsStore) {
        self.plan = plan
        self.settings = settings
    }

    var page: Page { Page(t("zoom plan"), subject: plan.shownName, keys: keys) }

    private var keys: [Hint] {
        if let changingLadder { return changingLadder.footerHints }
        if picking != nil { return Widgets.optionListHints }
        if plan.isBuiltin {
            return [Hint(key: "↑↓", label: t("move")), Hint(key: "esc", label: t("back"))]
        }
        if family == nil {
            return [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("choose the zoom levels")),
                Hint(key: "esc", label: t("back"))
            ]
        }
        return [
            Hint(key: "↑↓←→", label: t("move")),
            Hint(key: "space", label: t("add / remove")),
            Hint(key: "0", label: t("as it comes")),
            Hint(key: "esc", label: t("back"))
        ]
    }

    /// Nil on the row of the set of levels.
    var family: ZoomFamily? {
        if case .family(let family)? = ZoomPlanEditRow.all[safe: list.selected] { return family }
        return nil
    }

    var levels: LevelsProfile { LevelsProfile.with(id: plan.levelsID) ?? .smooth }

    var rungs: ZoomRungs { ZoomRungs(levels: levels.levels) }

    /// The reason why the last change was not saved.
    private var unsaved: String? { settings.saveFailure.map(Notice.unsaved) }

    /// From the plan, or else from the rules. Nil without rules on disk.
    func window(_ family: ZoomFamily) -> ZoomWindow? {
        plan.window(family)
            ?? survey?.spread(family).map { ZoomWindow(finest: $0.finest, coarsest: $0.coarsest) }
    }

    func tick(_ ctx: AppContext) {
        if survey == nil { survey = ZoomSurvey.beforeAnyPlan(at: StyleFolders.base, levels: levels) }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        ZoomPlanEditView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        ZoomPlanEditView(screen: self, theme: ctx.theme).drawPicker(into: s, rect: rect)
        changingLadder?.render(into: s, rect: rect, theme: ctx.theme)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, ladder) = changingLadder.take(key) {
            if answer == .confirmed { setLadder(ladder) }
            return .none
        }
        if let picking { return pick(key, at: picking) }
        if list.navigate(key, count: ZoomPlanEditRow.all.count) { return .none }
        switch key.command {
        case .left, .char("h"): column = max(0, column - 1)
        case .right, .char("l"): column = min(rungs.bits.count - 1, column + 1)
        case .enter:
            guard family == nil, isEditable() else { return .none }
            picking = LevelsProfile.all.firstIndex { $0.id == plan.levelsID } ?? 0
            message = nil
        case .char(" "):
            if isEditable(), let family { toggle(family) }
        case .char("0"):
            if isEditable(), let family { set(nil, for: family) }
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func isEditable() -> Bool {
        if plan.isBuiltin { message = t("this plan ships with kmap — copy it to make changes") }
        return !plan.isBuiltin
    }

    // MARK: The levels of a family

    private func toggle(_ family: ZoomFamily) {
        guard let now = window(family) else {
            message = t("no rule set on disk yet — build once and this fills in")
            return
        }
        guard let next = now.toggling(column) else {
            message = t("a family has to be drawn somewhere — use Hide on map instead")
            return
        }
        set(next, for: family)
    }

    /// A window equal to that of the rules is not kept.
    private func set(_ window: ZoomWindow?, for family: ZoomFamily) {
        plan.setWindow(nil, for: family)
        if let window, window != self.window(family) { plan.setWindow(window, for: family) }
        ZoomPlanStore(settings).save(plan)
        message = unsaved
    }

    // MARK: The set of levels

    private func pick(_ key: KeyEvent, at index: Int) -> Route {
        var index = index
        switch OptionListKeys.take(key, at: &index, count: LevelsProfile.all.count) {
        case .moved: picking = index
        case .choose:
            picking = nil
            let ladder = LevelsProfile.all[index]
            guard ladder.id != plan.levelsID else { break }
            if plan.windows.isEmpty { setLadder(ladder) } else { askToChange(to: ladder) }
        case .close: picking = nil
        case .quit: return .quit
        case nil: break
        }
        return .none
    }

    private func askToChange(to ladder: LevelsProfile) {
        let text = t(
            "%1$@ moves %2$d kind(s) of feature on these levels. On %3$@ a level means another scale, so every row goes back to what the style does.",
            plan.shownName,
            plan.windows.count,
            ladder.name
        )
        let dialog = Dialog(
            title: t("Another set of zoom levels"),
            body: [text],
            confirm: t("change"),
            cancel: t("cancel")
        )
        changingLadder = Question(dialog: dialog, subject: ladder)
    }

    /// Drops the windows, as a level of another set has another scale.
    private func setLadder(_ ladder: LevelsProfile) {
        plan.levelsID = ladder.id
        plan.windows = [:]
        survey = nil
        column = 0
        let profiles = ZoomPlanStore(settings).save(plan)
        let done =
            profiles == 0
            ? t("moved to %@ — the rows are back to what the style does", ladder.name)
            : t(
                "moved to %1$@, with %2$d profile(s) using it — the rows are back to what the style does",
                ladder.name,
                profiles
            )
        message = unsaved ?? done
    }
}
