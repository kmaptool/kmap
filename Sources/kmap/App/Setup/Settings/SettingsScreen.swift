import Foundation

/// Preferences that persist between builds.
final class SettingsScreen: Screen {
    var list = ListState()
    var editing: SettingsField?
    var draft = ""
    var message: String? { didSet { messageIsError = false } }
    /// A refusal or a failure, drawn as one.
    private(set) var messageIsError = false
    /// The open list: its field, its options, and the cursor in it.
    var picking: (field: SettingsField, labels: [String], at: Int)?
    /// The row the open list hangs under.
    var pickerRow: Int?
    /// Whether to empty a cache: hours of downloads go with 1 key.
    var asking: Question<SettingsField>?

    var page: Page { Page(t("settings"), keys: keys) }

    private var keys: [Hint] {
        if let asking { return asking.footerHints }
        if picking != nil { return Widgets.optionListHints }
        if let editing {
            var hints = [Hint(key: Glyph.enter, label: t("accept"))]
            if FilePicker.isAvailable, editing.wants != nil {
                hints.append(Hint(key: "^O", label: t("browse")))
            }
            hints.append(Hint(key: "esc", label: t("cancel")))
            return hints
        }
        return [
            Hint(key: "↑↓", label: t("field")),
            Hint(key: "←→", label: t("change")),
            Hint(key: Glyph.enter, label: t("edit")),
            Hint(key: "esc", label: t("save & back"))
        ]
    }

    private var values: SettingsValues { SettingsValues(screen: self) }

    private var caches: SettingsCacheClearing { SettingsCacheClearing(screen: self) }

    func refuse(_ text: String) {
        message = text
        messageIsError = true
    }

    func tick(_ ctx: AppContext) {
        ctx.refreshOverview()
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        SettingsView(screen: self).render(into: s, rect: rect, ctx: ctx)
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        SettingsView(screen: self).renderOverlay(into: s, rect: rect, ctx: ctx)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, field) = asking.take(key) {
            if answer == .confirmed { caches.clear(field, ctx) }
            return .none
        }
        if let field = editing { return handleEditing(field, key, ctx) }
        if picking != nil { return handlePicking(key, ctx) }

        let fields = SettingsField.allCases
        if list.navigate(key, count: fields.count) { return .none }
        switch key.command {
        case .left, .char("h"): values.adjust(fields[safe: list.selected], by: -1, ctx)
        case .right, .char("l"): values.adjust(fields[safe: list.selected], by: 1, ctx)
        case .esc:
            // Through an update, so what another kmap saved meanwhile stays.
            ctx.settings.update { _ in }
            return .pop
        case .ctrl("c"): return .quit
        case .enter:
            guard let field = fields[safe: list.selected] else { return .none }
            open(field, ctx)
        default: break
        }
        return .none
    }

    private func handleEditing(_ field: SettingsField, _ key: KeyEvent, _ ctx: AppContext) -> Route {
        switch key {
        case .ctrl("o"):
            if let wanted = field.wants,
                let chosen = FilePicker.choose(wanted, startingAt: Paths.expand(draft), prompt: field.label)
            {
                draft = chosen.nativePath
            }
        case .enter:
            values.commit(field, ctx)
            editing = nil
        case .esc: editing = nil
        case .ctrl("c"): return .quit
        case .backspace: if !draft.isEmpty { draft.removeLast() }
        case .char(let c): draft.append(c)
        case .paste(let text): draft += text.replacingOccurrences(of: "\n", with: "")
        default: break
        }
        return .none
    }

    private func handlePicking(_ key: KeyEvent, _ ctx: AppContext) -> Route {
        guard var open = picking else { return .none }
        switch OptionListKeys.take(key, at: &open.at, count: open.labels.count) {
        case .moved: picking = open
        case .choose:
            picking = nil
            values.choose(open.field, at: open.at, ctx)
        case .close: picking = nil
        case .quit: return .quit
        case nil: break
        }
        return .none
    }

    /// Enter: edit the text, clear the cache, or open the list.
    private func open(_ field: SettingsField, _ ctx: AppContext) {
        switch field {
        case .clearCache, .clearElevation:
            caches.ask(field, ctx)
        default:
            if field.isText {
                editing = field
                draft = values.currentText(field, ctx)
            } else if let list = values.dropdown(field, ctx) {
                picking = (field, list.labels, list.at)
            } else {
                values.adjust(field, by: 1, ctx)
            }
        }
    }
}
