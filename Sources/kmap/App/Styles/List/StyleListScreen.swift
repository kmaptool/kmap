import Foundation

final class StyleListScreen: Screen {
    private(set) var styles: [MapStyle] = []
    var list = ListState()
    private(set) var search = SearchBox()
    /// The style being renamed.
    private(set) var renaming: MapStyle?
    private(set) var name = TextPrompt()
    /// The style to delete, while the question is open.
    private(set) var deleting: DeletionQuestion<MapStyle>?
    private(set) var restoring: Question<MapStyle>?
    private(set) var notice = Notice()

    /// Reset when another screen opens, as it may change the library.
    private var isLoaded = false

    var page: Page { Page(t("styles"), subject: search.subject, keys: keys) }

    private var keys: [Hint] {
        if let restoring { return restoring.footerHints }
        if search.open { return search.hints }
        if let deleting { return deleting.hints }
        if renaming != nil {
            return [Hint(key: Glyph.enter, label: t("rename")), Hint(key: "esc", label: t("cancel"))]
        }
        return [
            Hint(key: "↑↓", label: t("move")),
            Hint(key: Glyph.enter, label: t("open")),
            Hint(key: "n", label: t("new")),
            Hint(key: "i", label: t("import")),
            Hint(key: "r", label: t("rename")),
            Hint(key: "d", label: t("delete")),
            Hint(key: "c", label: t("duplicate")),
            Hint(key: "o", label: t("restore the original")),
            Hint(key: "m", label: t("make default")),
            Hint(key: "/", label: t("search")),
            Hint(key: "esc", label: t("back"))
        ]
    }

    var matching: [MapStyle] {
        let query = search.query.lowercased()
        guard !query.isEmpty else { return styles }
        return styles.filter { style in
            [style.name, style.id, t(style.summary)].contains { $0.lowercased().contains(query) }
        }
    }

    func tick(_ ctx: AppContext) {
        if !isLoaded { reload(ctx, selecting: matching[safe: list.selected]?.typURL) }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        StyleListView(screen: self, defaultID: ctx.settings.settings.defaultStyleID, theme: ctx.theme)
            .draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, style) = restoring.take(key) {
            if answer == .confirmed { restore(style, ctx) }
            return .none
        }
        if let (answer, style) = deleting.take(key) {
            if answer == .yes { delete(style, ctx) }
            return answer == .quit ? .quit : .none
        }
        if search.open { return search.take(key, list: &list) }
        if let renaming { return type(key, for: renaming, ctx) }

        let matching = matching
        if list.navigate(key, count: matching.count) { return .none }
        switch key.command {
        case .char("/"):
            search.open = true
            notice.clear()
        case .char("n"): return addStyle(ctx)
        case .char("i"): return open(ImportTypScreen())
        case .ctrl("r"):
            reload(ctx)
            notice.say(tn("%d style(s)", styles.count))
        case .esc: return search.drop(list: &list) ? .none : .pop
        case .ctrl("c"): return .quit
        default:
            guard let style = matching[safe: list.selected] else { return .none }
            return act(on: style, key.command, ctx)
        }
        return .none
    }

    // MARK: The commands on a style

    private func act(on style: MapStyle, _ key: KeyEvent, _ ctx: AppContext) -> Route {
        switch key {
        case .enter: return open(StyleDetailScreen(style: style))
        case .char("r"):
            guard isInLibrary(style, or: t("only a style in your library can be renamed")) else { break }
            renaming = style
            name.text = style.name
            notice.clear()
        case .char("d"):
            if isInLibrary(style, or: t("only a style in your library can be deleted")) {
                deleting = DeletionQuestion(subject: style)
            }
        case .char("c"): copy(style, ctx)
        case .char("o"): askToRestore(style)
        case .char("m"):
            if notice.sayMissing(style.missingFile) { break }
            ctx.settings.update { $0.defaultStyleID = style.id }
            if !notice.sayUnsaved(ctx.settings) { notice.say(t("%@ is now the default", style.name)) }
        default: break
        }
        return .none
    }

    private func isInLibrary(_ style: MapStyle, or refusal: String) -> Bool {
        guard style.libraryFile == nil else { return true }
        notice.say(refusal, error: true)
        return false
    }

    private func addStyle(_ ctx: AppContext) -> Route {
        attempt {
            let url = try TypLibrary.create(named: "new style")
            reload(ctx, selecting: url)
            return self.style(at: url).map { open(StyleDetailScreen(style: $0)) }
        } ?? .none
    }

    private func copy(_ style: MapStyle, _ ctx: AppContext) {
        attempt {
            let copy: URL
            if let shipped = ShippedPalette.with(id: style.id) {
                copy = try TypLibrary.adopt(source: try shipped.typText(), named: style.name)
            } else if let url = style.libraryFile {
                copy = try TypEntry.duplicate(url)
            } else {
                notice.say(t("only a style in your library can be copied"), error: true)
                return
            }
            reload(ctx, selecting: copy)
            notice.say(t("copied to %@", copy.deletingPathExtension().lastPathComponent))
        }
    }

    private func askToRestore(_ style: MapStyle) {
        guard isInLibrary(style, or: t("only a style in your library can be restored")),
            let url = style.libraryFile
        else { return }
        guard TypKeptFiles.original(of: url) != nil else {
            notice.say(t("this style has no original kept — nothing was imported to go back to"), error: true)
            return
        }
        restoring = Question(dialog: StyleRestoreDialog.dialog(for: style), subject: style)
    }

    private func restore(_ style: MapStyle, _ ctx: AppContext) {
        guard let url = style.libraryFile else { return }
        attempt {
            try TypEntry.restore(url)
            reload(ctx, selecting: url)
            notice.say(t("%@ is back as it was imported", style.name))
        }
    }

    private func delete(_ style: MapStyle, _ ctx: AppContext) {
        guard let url = style.libraryFile else { return }
        attempt {
            try TypEntry.delete(url)
            reload(ctx)
            guard let succession = StyleSuccession(of: style, among: styles, in: ctx.settings.settings) else {
                notice.say(t("deleted %@", style.name))
                return
            }
            if let next = succession.next {
                StyleUse.move(from: style, to: next.id, in: ctx.settings)
                if notice.sayUnsaved(ctx.settings) { return }
            }
            notice.say(succession.message)
        }
    }

    // MARK: The name

    private func type(_ key: KeyEvent, for style: MapStyle, _ ctx: AppContext) -> Route {
        switch name.handle(key) {
        case .typing: break
        case .quit: return .quit
        case .cancelled: renaming = nil
        case .accepted(let wanted):
            renaming = nil
            rename(style, to: wanted, ctx)
        }
        return .none
    }

    private func rename(_ style: MapStyle, to wanted: String, _ ctx: AppContext) {
        guard let url = style.libraryFile else { return }
        attempt {
            let moved = try TypEntry.rename(url, to: wanted)
            reload(ctx, selecting: moved)
            // The id comes from the name.
            if let renamed = self.style(at: moved), renamed.id != style.id {
                StyleUse.move(from: style, to: renamed.id, in: ctx.settings)
                if notice.sayUnsaved(ctx.settings) { return }
            }
            notice.say(t("renamed to %@", moved.deletingPathExtension().lastPathComponent))
        }
    }

    // MARK: The library

    @discardableResult
    private func attempt<T>(_ change: () throws -> T?) -> T? {
        do {
            return try change()
        } catch {
            notice.say(error.localizedDescription, error: true)
            return nil
        }
    }

    private func open(_ screen: Screen) -> Route {
        isLoaded = false
        return .push(screen)
    }

    /// By the resolved path, as a library behind a link has 2 paths.
    private func style(at url: URL) -> MapStyle? {
        styles.first { $0.typURL?.sameFile(as: url) == true }
    }

    /// - Parameter url: the search is dropped if it hides this style.
    private func reload(_ ctx: AppContext, selecting url: URL? = nil) {
        styles = ctx.styles.availableStyles()
        isLoaded = true
        guard let url, let wanted = style(at: url) else { return }
        if !matching.contains(wanted) { search.query = "" }
        list.selected = matching.firstIndex(of: wanted) ?? list.selected
    }
}
