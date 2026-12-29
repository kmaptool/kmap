import Foundation

final class ProfilesScreen: Screen {
    var profiles: [BuildProfile] = []
    var styles: [MapStyle]?
    var list = ListState()
    var notice = Notice()
    var search = SearchPrompt()
    var naming: ProfileNaming?
    var name = TextPrompt()
    var confirming: BuildProfile?

    var page: Page { Page(t("profiles"), subject: search.subject, keys: keys) }

    private var keys: [Hint] {
        if search.open { return search.hints }
        if confirming != nil {
            return [Hint(key: "y", label: t("delete")), Hint(key: "n", label: t("keep it"))]
        }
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

    var filtered: [BuildProfile] {
        guard !search.query.isEmpty else { return profiles }
        let q = search.query.lowercased()
        return profiles.filter { $0.name.lowercased().contains(q) }
    }

    func tick(_ ctx: AppContext) {
        profiles = ProfileStore(ctx.settings).all
        if styles == nil { styles = ctx.styles.availableStyles() }
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if search.open { return search.take(key, list: &list) }
        if naming != nil { return handleNaming(key, ctx: ctx) }
        if let profile = confirming { return handleConfirm(key, profile: profile, ctx: ctx) }

        let visible = filtered
        if list.navigate(key, count: visible.count) { return .none }
        switch key {
        case .enter:
            guard let profile = visible[safe: list.selected] else { return .none }
            return .push(edit(profile, ctx))
        case .char(let typed):
            command(Keys.latin(typed), visible: visible, ctx: ctx)
        case .esc:
            if search.drop(list: &list) { return .none }
            return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func command(_ letter: Character?, visible: [BuildProfile], ctx: AppContext) {
        switch letter {
        case "/":
            search.open = true
            notice.clear()
        case "n":
            naming = .fresh
            name.text = ""
            notice.clear()
        case "c":
            guard let profile = visible[safe: list.selected] else { return }
            naming = .copy(profile)
            name.text = ProfileStore(ctx.settings).uniqueName(profile.name)
            notice.clear()
        case "r":
            guard let profile = visible[safe: list.selected] else { return }
            naming = .rename(profile.id)
            name.text = profile.name
            notice.clear()
        case "d":
            guard let profile = visible[safe: list.selected] else { return }
            guard profiles.count > 1 else {
                notice.say(t("the last profile stays — the build screen opens on one"), error: true)
                return
            }
            confirming = profile
        case "m":
            guard let profile = visible[safe: list.selected] else { return }
            switch ProfileStore(ctx.settings).use(profile.id) {
            case .success: notice.say(t("the build screen opens on %@", profile.name))
            case .failure(let error): notice.sayUnsaved(error)
            }
        default: break
        }
    }

    private func edit(_ profile: BuildProfile, _ ctx: AppContext) -> ProfileEditScreen {
        ProfileEditScreen(profile: profile, settings: ctx.settings, hasSeamPatch: ctx.toolchain.mkgmapIsPatched)
    }

    private func handleNaming(_ key: KeyEvent, ctx: AppContext) -> Route {
        switch name.handle(key) {
        case .typing: break
        case .quit: return .quit
        case .cancelled: naming = nil
        case .accepted(let wanted):
            let what = naming
            naming = nil
            switch what {
            case .fresh:
                // From the defaults and the default style, not from the highlighted profile.
                var choices = BuildChoices()
                choices.styleID = ctx.settings.settings.defaultStyleID
                let made = ProfileStore(ctx.settings).add(named: wanted, choices: choices)
                profiles = ProfileStore(ctx.settings).all
                select(made.id)
                guard !notice.sayUnsaved(ctx.settings) else { return .none }
                return .push(edit(made, ctx))
            case .copy(let source):
                let made = ProfileStore(ctx.settings).add(
                    named: wanted.isEmpty ? source.name : wanted,
                    choices: source.choices
                )
                profiles = ProfileStore(ctx.settings).all
                select(made.id)
                if !notice.sayUnsaved(ctx.settings) { notice.say(t("copied to %@", made.name)) }
            case .rename(let id):
                guard !wanted.isEmpty else { return .none }
                ProfileStore(ctx.settings).rename(id, to: wanted)
                profiles = ProfileStore(ctx.settings).all
                select(id)
                if !notice.sayUnsaved(ctx.settings), let now = ProfileStore(ctx.settings).profile(id) {
                    notice.say(t("renamed to %@", now.name))
                }
            case .none: break
            }
        }
        return .none
    }

    private func handleConfirm(_ key: KeyEvent, profile: BuildProfile, ctx: AppContext) -> Route {
        switch YesNo.answer(key) {
        case .yes:
            confirming = nil
            let wasCurrent = ProfileStore(ctx.settings).current.id == profile.id
            guard ProfileStore(ctx.settings).delete(profile.id) else {
                profiles = ProfileStore(ctx.settings).all
                list.jump(to: min(list.selected, filtered.count - 1), count: filtered.count)
                notice.say(
                    profiles.contains(where: { $0.id == profile.id })
                        ? t("the last profile stays — the build screen opens on one")
                        : t("%@ is already gone — another kmap deleted it", profile.name),
                    error: true
                )
                return .none
            }
            profiles = ProfileStore(ctx.settings).all
            list.jump(to: min(list.selected, filtered.count - 1), count: filtered.count)
            if notice.sayUnsaved(ctx.settings) { return .none }
            guard wasCurrent else {
                notice.say(t("deleted %@", profile.name))
                return .none
            }
            notice.say(
                t(
                    "deleted %@ — the build screen now opens on %@",
                    profile.name,
                    ProfileStore(ctx.settings).current.name
                )
            )
        case .no: confirming = nil
        case .quit: return .quit
        case nil: break
        }
        return .none
    }

    private func select(_ id: String) {
        guard let at = filtered.firstIndex(where: { $0.id == id }) else { return }
        list.selected = at
    }
}
