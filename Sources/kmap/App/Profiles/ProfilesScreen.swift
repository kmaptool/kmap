import Foundation

final class ProfilesScreen: Screen {
    private(set) var profiles: [BuildProfile] = []
    /// Nil before the first frame.
    private(set) var styles: [MapStyle]?
    var list = ListState()
    private(set) var search = SearchBox()
    private(set) var naming: ProfileNaming?
    private(set) var name = TextPrompt()
    /// The profile to delete, while the question is open.
    private(set) var deleting: DeletionQuestion<BuildProfile>?
    private(set) var notice = Notice()

    var page: Page { Page(t("profiles"), subject: search.subject, keys: keys) }

    private var keys: [Hint] {
        if search.open { return search.hints }
        if let deleting { return deleting.hints }
        if naming != nil {
            return [Hint(key: Glyph.enter, label: t("accept")), Hint(key: "esc", label: t("cancel"))]
        }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: Glyph.enter, label: t("open")),
            Hint(key: "n", label: t("new")),
            Hint(key: "c", label: t("copy")),
            Hint(key: "r", label: t("rename")),
            Hint(key: "d", label: t("delete")),
            Hint(key: "m", label: t("make current")),
            Hint(key: "/", label: t("search")),
            Hint(key: "esc", label: t("back"))
        ]
    }

    var matching: [BuildProfile] {
        let query = search.query.lowercased()
        return query.isEmpty ? profiles : profiles.filter { $0.name.lowercased().contains(query) }
    }

    func tick(_ ctx: AppContext) {
        profiles = ProfileStore(ctx.settings).all
        if styles == nil { styles = ctx.styles.availableStyles() }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let current = ProfileStore(ctx.settings).current.id
        ProfilesView(screen: self, currentID: current, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, profile) = deleting.take(key) {
            if answer == .yes { delete(profile, ctx) }
            return answer == .quit ? .quit : .none
        }
        if search.open { return search.take(key, list: &list) }
        if let naming { return type(key, for: naming, ctx) }

        let matching = matching
        if list.navigate(key, count: matching.count) { return .none }
        let selected = matching[safe: list.selected]
        switch key.command {
        case .enter: return selected.map { .push(editor(of: $0, ctx)) } ?? .none
        case .char("/"):
            search.open = true
            notice.clear()
        case .char("n"): ask(for: .fresh, "")
        case .char("c"):
            if let selected { ask(for: .copy(selected), ProfileStore(ctx.settings).uniqueName(selected.name)) }
        case .char("r"):
            if let selected { ask(for: .rename(selected), selected.name) }
        case .char("d"):
            guard let selected else { return .none }
            if profiles.count > 1 { deleting = DeletionQuestion(subject: selected) } else { sayLastStays() }
        case .char("m"):
            if let selected { makeCurrent(selected, ctx) }
        case .esc: return search.drop(list: &list) ? .none : .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func makeCurrent(_ profile: BuildProfile, _ ctx: AppContext) {
        let store = ProfileStore(ctx.settings)
        switch store.use(profile.id) {
        case .success(true): notice.say(t("the build screen opens on %@", profile.name))
        case .success(false):
            reload(store)
            sayGone(profile)
        case .failure(let error): notice.sayUnsaved(error)
        }
    }

    // MARK: The name

    private func ask(for naming: ProfileNaming, _ suggestion: String) {
        self.naming = naming
        name.text = suggestion
        notice.clear()
    }

    private func type(_ key: KeyEvent, for naming: ProfileNaming, _ ctx: AppContext) -> Route {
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

    private func accept(_ wanted: String, for naming: ProfileNaming, _ ctx: AppContext) -> Route {
        let store = ProfileStore(ctx.settings)
        switch naming {
        case .fresh:
            var choices = BuildChoices()
            choices.styleID = ctx.settings.settings.defaultStyleID
            let made = store.add(named: wanted, choices: choices)
            reload(store, selecting: made.id)
            return notice.sayUnsaved(ctx.settings) ? .none : .push(editor(of: made, ctx))
        case .copy(let source):
            let made = store.add(named: wanted.isEmpty ? source.name : wanted, choices: source.choices)
            reload(store, selecting: made.id)
            if !notice.sayUnsaved(ctx.settings) { notice.say(t("copied to %@", made.name)) }
        case .rename(let profile):
            guard !wanted.isEmpty else { return .none }
            store.rename(profile.id, to: wanted)
            reload(store, selecting: profile.id)
            if notice.sayUnsaved(ctx.settings) { return .none }
            if let renamed = store.profile(profile.id) {
                notice.say(t("renamed to %@", renamed.name))
            } else {
                sayGone(profile)
            }
        }
        return .none
    }

    private func editor(of profile: BuildProfile, _ ctx: AppContext) -> Screen {
        ProfileEditScreen(profile: profile, settings: ctx.settings, hasSeamPatch: ctx.toolchain.mkgmapIsPatched)
    }

    // MARK: Deletion

    private func delete(_ profile: BuildProfile, _ ctx: AppContext) {
        let store = ProfileStore(ctx.settings)
        let wasCurrent = store.current.id == profile.id
        let isDeleted = store.delete(profile.id)
        reload(store)
        guard isDeleted else {
            if profiles.contains(where: { $0.id == profile.id }) { sayLastStays() } else { sayGone(profile) }
            return
        }
        if notice.sayUnsaved(ctx.settings) { return }
        let current = store.current.name
        notice.say(
            wasCurrent
                ? t("deleted %@ — the build screen now opens on %@", profile.name, current)
                : t("deleted %@", profile.name)
        )
    }

    private func sayLastStays() {
        notice.say(t("the last profile stays — the build screen opens on one"), error: true)
    }

    private func sayGone(_ profile: BuildProfile) {
        notice.say(t("%@ is already gone — another kmap deleted it", profile.name), error: true)
    }

    private func reload(_ store: ProfileStore, selecting id: String? = nil) {
        profiles = store.all
        let matching = matching
        let at = matching.firstIndex { $0.id == id } ?? min(list.selected, matching.count - 1)
        list.jump(to: at, count: matching.count)
    }
}
