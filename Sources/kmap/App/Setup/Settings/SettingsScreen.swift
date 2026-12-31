import Foundation

final class SettingsScreen: Screen {
    var list = ListState()
    /// The setting being typed.
    private(set) var editing: SettingsField?
    private(set) var draft = TextPrompt()
    private(set) var picker: SettingsPicker?
    /// The cache to clear, while the question is open.
    private(set) var clearing: Question<SettingsField>?
    private(set) var notice = Notice()

    var page: Page { Page(t("settings"), keys: keys) }

    private var keys: [Hint] {
        if let clearing { return clearing.footerHints }
        if picker != nil { return Widgets.optionListHints }
        if let editing {
            let browse = FilePicker.isAvailable && editing.wants != nil ? [Hint(key: "^O", label: t("browse"))] : []
            return [Hint(key: Glyph.enter, label: t("accept"))] + browse + [Hint(key: "esc", label: t("cancel"))]
        }
        return [
            Hint(key: "↑↓", label: t("field")),
            Hint(key: "←→", label: t("change")),
            Hint(key: Glyph.enter, label: t("edit")),
            Hint(key: "esc", label: t("save & back"))
        ]
    }

    func tick(_ ctx: AppContext) {
        ctx.storage.refresh(at: ctx.frame)
        ctx.tools.refresh()
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        SettingsView(screen: self, ctx: ctx).draw(into: s, rect: rect)
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        SettingsView(screen: self, ctx: ctx).drawPicker(into: s, rect: rect)
        clearing?.render(into: s, rect: rect, theme: ctx.theme)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, field) = clearing.take(key) {
            if answer == .confirmed { clear(field, ctx) }
            return .none
        }
        if let editing { return type(key, into: editing, ctx) }
        if let picker { return pick(key, in: picker, ctx) }

        let fields = SettingsField.allCases
        if list.navigate(key, count: fields.count) { return .none }
        guard let field = fields[safe: list.selected] else { return .none }
        switch key.command {
        case .left, .char("h"): step(field, by: -1, ctx)
        case .right, .char("l"): step(field, by: 1, ctx)
        case .enter: open(field, ctx)
        case .esc:
            // Every change is saved at once, so this only creates a missing file.
            ctx.settings.update { _ in }
            return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func open(_ field: SettingsField, _ ctx: AppContext) {
        if field == .clearCache || field == .clearElevation {
            askToClear(field)
        } else if field.isText {
            editing = field
            draft.text = SettingsPath(store: ctx.settings).text(of: field)
        } else {
            picker = SettingsOptions(store: ctx.settings).picker(for: field)
        }
    }

    // MARK: Values

    private func step(_ field: SettingsField, by delta: Int, _ ctx: AppContext) {
        let options = SettingsOptions(store: ctx.settings)
        if options.picker(for: field) != nil { notice = options.step(field, by: delta) }
    }

    private func pick(_ key: KeyEvent, in open: SettingsPicker, _ ctx: AppContext) -> Route {
        var open = open
        switch OptionListKeys.take(key, at: &open.at, count: open.labels.count) {
        case .moved: picker = open
        case .choose:
            picker = nil
            notice = SettingsOptions(store: ctx.settings).choose(open.at, of: open.field)
        case .close: picker = nil
        case .quit: return .quit
        case nil: break
        }
        return .none
    }

    private func type(_ key: KeyEvent, into field: SettingsField, _ ctx: AppContext) -> Route {
        if key == .ctrl("o") {
            browse(field)
            return .none
        }
        switch draft.handle(key) {
        case .typing: break
        case .cancelled: editing = nil
        case .quit: return .quit
        case .accepted(let text):
            editing = nil
            notice = SettingsPath(store: ctx.settings).save(text, as: field)
            // The list of the tools is by the old paths.
            if !notice.isError, field == .mkgmapJar || field == .javaBinary { ctx.tools.refresh(force: true) }
        }
        return .none
    }

    private func browse(_ field: SettingsField) {
        guard let wanted = field.wants else { return }
        let chosen = FilePicker.choose(wanted, startingAt: PathText.expand(draft.text), prompt: field.label)
        if let chosen { draft.text = chosen.nativePath }
    }

    // MARK: Caches

    private func askToClear(_ field: SettingsField) {
        let cache = SettingsCacheClearing(field: field)
        guard !cache.isUnderWay else {
            notice.say(t("clearing…"))
            return
        }
        guard let question = cache.question() else {
            notice.say(t("the cache is empty — nothing to clear"))
            return
        }
        if cache.isInUse { refuseToClear() } else { clearing = question }
    }

    private func clear(_ field: SettingsField, _ ctx: AppContext) {
        let cache = SettingsCacheClearing(field: field)
        guard !cache.isUnderWay else {
            notice.say(t("clearing…"))
            return
        }
        let isStarted = cache.start { [weak self] result in
            self?.notice.say(result)
            ctx.storage.refresh(at: ctx.frame, force: true)
        }
        if isStarted { notice.say(t("clearing…")) } else { refuseToClear() }
    }

    private func refuseToClear() {
        notice.say(t("the cache is in use by another kmap process — retry later"), error: true)
    }
}
