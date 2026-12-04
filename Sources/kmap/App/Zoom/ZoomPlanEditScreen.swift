import Foundation

final class ZoomPlanEditScreen: Screen {
    var plan: ZoomPlan
    private let settings: SettingsStore
    var list = ListState()
    var column = 0
    var survey: ZoomSurvey?
    var message: String?
    var picking: Int?
    /// An open list hangs under its row.
    var fieldRows: [String: Int] = [:]
    var familyScroll = 0
    var changingLadder: Question<LevelsProfile>?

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
        if case .ladder? = rows[safe: list.selected] {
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

    var levels: LevelsProfile {
        LevelsProfile.all.first { $0.id == plan.levelsID } ?? .smooth
    }

    var rungs: ZoomRungs { ZoomRungs(levels: levels.levels) }
    var rows: [ZoomPlanEditRow] { [.ladder] + ZoomFamily.all.map(ZoomPlanEditRow.family) }

    func tick(_ ctx: AppContext) {
        if survey == nil {
            survey = ZoomSurvey.beforeAnyPlan(at: StyleFolders.base, levels: levels)
        }
    }

    func window(_ family: ZoomFamily) -> ZoomWindow? {
        if let asked = plan.window(family) { return asked }
        guard let spread = survey?.spread(family) else { return nil }
        return ZoomWindow(finest: spread.finest, coarsest: spread.coarsest)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, ladder) = changingLadder.take(key) {
            if answer == .confirmed { setLadder(ladder) }
            return .none
        }
        if picking != nil { return handlePicking(key) }
        let rows = self.rows
        if list.navigate(key, count: rows.count) { return .none }
        switch key.command {
        case .left, .char("h"): column = max(0, column - 1)
        case .right, .char("l"): column = min(rungs.bits.count - 1, column + 1)
        case .enter:
            guard case .ladder? = rows[safe: list.selected] else { return .none }
            guard !plan.isBuiltin else { return refuse() }
            picking = LevelsProfile.all.firstIndex { $0.id == plan.levelsID } ?? 0
            message = nil
        case .char(let typed) where typed == " ":
            toggle()
        case .char(let typed) where Keys.latin(typed) == "0":
            guard !plan.isBuiltin else { return refuse() }
            guard case .family(let family)? = rows[safe: list.selected] else { return .none }
            plan.setWindow(nil, for: family)
            save()
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func refuse() -> Route {
        message = t("this plan ships with kmap — copy it to make changes")
        return .none
    }

    /// A window is a continuous run: adding beyond the end fills the gap, and removing from the
    /// middle drops the shorter side.
    private func toggle() {
        guard !plan.isBuiltin else { _ = refuse(); return }
        guard case .family(let family)? = rows[safe: list.selected] else { return }
        guard let now = window(family) else {
            message = t("no rule set on disk yet — build once and this fills in")
            return
        }
        let rung = column
        let next: ZoomWindow
        if now.contains(rung) {
            guard now.count > 1 else {
                message = t("a family has to be drawn somewhere — use Hide on map instead")
                return
            }
            let low = now.rungs.lowerBound, high = now.rungs.upperBound
            if rung == low || (rung != high && rung - low <= high - rung) {
                next = .init(finest: rung + 1, coarsest: high)
            } else {
                next = .init(finest: low, coarsest: rung - 1)
            }
        } else if rung < now.rungs.lowerBound {
            next = .init(finest: rung, coarsest: now.rungs.upperBound)
        } else {
            next = .init(finest: now.rungs.lowerBound, coarsest: rung)
        }

        // A window matching the style's own spread is stored as nil.
        if let spread = survey?.spread(family),
            next.rungs.lowerBound == spread.finest, next.rungs.upperBound == spread.coarsest
        {
            plan.setWindow(nil, for: family)
        } else {
            plan.setWindow(next, for: family)
        }
        save()
    }

    /// Says so where the settings file refused it.
    @discardableResult
    private func save() -> Bool {
        settings.saveZoomPlan(plan)
        guard let failure = settings.saveFailure else {
            message = nil
            return true
        }
        message = t("could not save the settings: %@", failure.localizedDescription)
        return false
    }

    private func handlePicking(_ key: KeyEvent) -> Route {
        guard var at = picking else { return .none }
        switch OptionListKeys.take(key, at: &at, count: LevelsProfile.all.count) {
        case .moved: picking = at
        case .choose:
            picking = nil
            let ladder = LevelsProfile.all[at]
            guard ladder.id != plan.levelsID, !plan.windows.isEmpty else {
                setLadder(ladder)
                return .none
            }
            // Every row this plan moved goes back to the style's: asked, it cannot be undone.
            changingLadder = Question(
                dialog: Dialog(
                    title: t("Another set of zoom levels"),
                    body: [
                        t(
                            "%1$@ moves %2$d kind(s) of feature on these levels. On %3$@ a level means another scale, so every row goes back to what the style does.",
                            plan.shownName,
                            plan.windows.count,
                            ladder.name
                        )
                    ],
                    confirm: t("change"),
                    cancel: t("cancel")
                ),
                subject: ladder
            )
        case .close: picking = nil
        case .quit: return .quit
        case nil: break
        }
        return .none
    }

    /// Every window goes, as an index means another rung there. The profiles with the plan follow.
    private func setLadder(_ ladder: LevelsProfile) {
        guard ladder.id != plan.levelsID else { return }
        let was = plan.levelsID
        plan.levelsID = ladder.id
        plan.windows = [:]
        survey = nil
        column = 0
        guard save() else { return }
        var moved = 0
        settings.update { settings in
            for at in settings.profiles.indices
            where settings.profiles[at].choices.zoomPlanID == plan.id && settings.profiles[at].choices.levelsID == was {
                settings.profiles[at].choices.levelsID = ladder.id
                moved += 1
            }
        }
        message =
            moved == 0
            ? t("moved to %@ — the rows are back to what the style does", ladder.name)
            : t(
                "moved to %1$@, with %2$d profile(s) using it — the rows are back to what the style does",
                ladder.name,
                moved
            )
    }
}
