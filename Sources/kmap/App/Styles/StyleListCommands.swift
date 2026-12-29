import Foundation

extension StyleListScreen {
    func command(_ letter: Character?, visible: [MapStyle], ctx: AppContext) -> Route {
        switch letter {
        case "/":
            search.open = true
            notice.clear()
        case "n":
            return newStyle(ctx)
        case "i":
            scanned = false
            return .push(ImportTypScreen())
        case "r":
            guard let style = visible[safe: list.selected] else { return .none }
            beginRename(style)
        case "d":
            guard let style = visible[safe: list.selected] else { return .none }
            guard libraryFile(of: style) != nil else {
                notice.say(t("only a style in your library can be deleted"), error: true)
                return .none
            }
            confirming = style
        case "c":
            guard let style = visible[safe: list.selected] else { return .none }
            copyStyle(style, ctx)
        case "o":
            guard let style = visible[safe: list.selected] else { return .none }
            beginRestore(style)
        case "m":
            guard let style = visible[safe: list.selected] else { return .none }
            ctx.settings.update { $0.defaultStyleID = style.id }
            if !notice.sayUnsaved(ctx.settings) { notice.say(t("%@ is now the default", style.name)) }
        default: break
        }
        return .none
    }

    func restore(_ style: MapStyle, _ ctx: AppContext) {
        guard let url = libraryFile(of: style) else { return }
        do {
            try TypEntry.restore(url)
            reload(ctx, select: url)
            notice.say(t("%@ is back as it was imported", style.name))
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
    }

    func handleRename(_ key: KeyEvent, ctx: AppContext) -> Route {
        switch name.handle(key) {
        case .typing: break
        case .quit: return .quit
        case .cancelled: renaming = false
        case .accepted(let wanted):
            renaming = false
            guard let style = filtered[safe: list.selected], let url = libraryFile(of: style) else { return .none }
            let wasDefault = StyleCatalog.isID(ctx.settings.settings.defaultStyleID, of: style)
            do {
                let moved = try TypEntry.rename(url, to: wanted)
                reload(ctx, select: moved)
                // The id follows the name, so the default and the profiles follow the id.
                if let now = styles.first(where: { $0.typURL?.sameFile(as: moved) == true }), now.id != style.id {
                    ctx.settings.update { settings in
                        if wasDefault { settings.defaultStyleID = now.id }
                        for at in settings.profiles.indices
                        where StyleCatalog.isID(settings.profiles[at].choices.styleID, of: style) {
                            settings.profiles[at].choices.styleID = now.id
                        }
                    }
                    if notice.sayUnsaved(ctx.settings) { return .none }
                }
                notice.say(t("renamed to %@", moved.deletingPathExtension().lastPathComponent))
            } catch {
                notice.say(error.localizedDescription, error: true)
            }
        }
        return .none
    }

    func handleConfirm(_ key: KeyEvent, style: MapStyle, ctx: AppContext) -> Route {
        switch YesNo.answer(key) {
        case .yes:
            confirming = nil
            delete(style, ctx)
        case .no: confirming = nil
        case .quit: return .quit
        case nil: break
        }
        return .none
    }

    private func beginRename(_ style: MapStyle) {
        guard libraryFile(of: style) != nil else {
            notice.say(t("only a style in your library can be renamed"), error: true)
            return
        }
        renaming = true
        name.text = style.name
        notice.clear()
    }

    private func copyStyle(_ style: MapStyle, _ ctx: AppContext) {
        do {
            let copy: URL
            if let shipped = ShippedPalette.with(id: style.id) {
                copy = try TypLibrary.adopt(source: try shipped.typText(), named: style.name)
            } else if let url = libraryFile(of: style) {
                copy = try TypEntry.duplicate(url)
            } else {
                notice.say(t("only a style in your library can be copied"), error: true)
                return
            }
            reload(ctx, select: copy)
            notice.say(t("copied to %@", copy.deletingPathExtension().lastPathComponent))
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
    }

    private func beginRestore(_ style: MapStyle) {
        guard let url = libraryFile(of: style) else {
            notice.say(t("only a style in your library can be restored"), error: true)
            return
        }
        guard TypKeptFiles.original(of: url) != nil else {
            notice.say(t("this style has no original kept — nothing was imported to go back to"), error: true)
            return
        }
        asking = Question(
            dialog: Dialog(
                title: t("Overwrite"),
                body: [
                    t(
                        "%@ will be rewritten from the binary kept when it was"
                            + " imported. Everything changed in it since is lost.",
                        style.name
                    ),
                    t("The copy kept at import is not touched, so this can be done again.")
                ],
                detail: [(t("style"), style.name)],
                confirm: t("restore"),
                cancel: t("cancel"),
                tone: .plain
            ),
            subject: style
        )
    }

    /// The default and the profiles that build with it move to another style.
    private func delete(_ style: MapStyle, _ ctx: AppContext) {
        guard let url = libraryFile(of: style) else { return }
        let settings = ctx.settings.settings
        let wasDefault = StyleCatalog.isID(settings.defaultStyleID, of: style)
        let users = settings.profiles.filter { StyleCatalog.isID($0.choices.styleID, of: style) }.count
        do {
            try TypEntry.delete(url)
            reload(ctx)
            guard wasDefault || users > 0 else {
                notice.say(t("deleted %@", style.name))
                return
            }
            let replacement =
                styles.first { libraryFile(of: $0) != nil }
                ?? styles.first { $0.id == "plain" }
                ?? styles.first
            guard let replacement else {
                notice.say(t("deleted %@ — nothing is left to be the default", style.name))
                return
            }
            ctx.settings.update { settings in
                if wasDefault { settings.defaultStyleID = replacement.id }
                for at in settings.profiles.indices
                where StyleCatalog.isID(settings.profiles[at].choices.styleID, of: style) {
                    settings.profiles[at].choices.styleID = replacement.id
                }
            }
            if notice.sayUnsaved(ctx.settings) { return }
            if wasDefault {
                notice.say(t("deleted %@ — it was the default, which is now %@", style.name, replacement.name))
            } else {
                notice.say(
                    tn("deleted %2$@ — %1$d profile(s) now build with %3$@", users, style.name, replacement.name)
                )
            }
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
    }

    private func newStyle(_ ctx: AppContext) -> Route {
        do {
            let url = try TypLibrary.create(named: "new style")
            reload(ctx, select: url)
            // A library behind a symlink has 2 spellings.
            guard let style = styles.first(where: { $0.typURL?.sameFile(as: url) == true }) else { return .none }
            scanned = false
            return .push(StyleDetailScreen(style: style))
        } catch {
            notice.say(error.localizedDescription, error: true)
            return .none
        }
    }
}
