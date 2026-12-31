import Foundation

/// Every setting has 2 rows, the value and the help.
@MainActor
struct SettingsView {
    private static let rowHeight = 2
    private static let helpIndent = 20

    let screen: SettingsScreen
    let ctx: AppContext

    private var theme: Theme { ctx.theme }

    func draw(into s: Surface, rect: Rect) {
        let fields = SettingsField.allCases
        let visible = visible(in: rect)
        let rows = Widgets.rowsBeside(scrollBarOf: rect, count: fields.count, visible: visible)
        var y = rect.y
        for index in screen.list.window(count: fields.count, visible: visible) where y + 1 < rect.maxY {
            let area = Rect(x: rows.x, y: y, w: rows.w, h: Self.rowHeight)
            draw(fields[index], into: s, rect: area, isSelected: index == screen.list.selected)
            y += Self.rowHeight
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.list.offset,
            count: fields.count,
            visible: visible,
            theme: theme,
            rowHeight: Self.rowHeight
        )
        if y < rect.maxY {
            let row = Rect(x: rect.x + 2, y: y, w: rect.w - 2, h: 1)
            screen.notice.draw(into: s, rect: row, theme: theme)
        }
    }

    func drawPicker(into s: Surface, rect: Rect) {
        let fields = SettingsField.allCases
        guard let picker = screen.picker, let index = fields.firstIndex(of: picker.field) else { return }
        let window = screen.list.window(count: fields.count, visible: visible(in: rect))
        guard window.contains(index) else { return }
        Widgets.optionList(
            s,
            within: rect,
            anchorRow: rect.y + (index - window.lowerBound) * Self.rowHeight,
            options: picker.labels,
            at: picker.at,
            theme: theme,
            indent: Self.helpIndent
        )
    }

    /// The last row is for the message.
    private func visible(in rect: Rect) -> Int { max(1, (rect.h - 1) / Self.rowHeight) }

    private func draw(_ field: SettingsField, into s: Surface, rect: Rect, isSelected: Bool) {
        let width = rect.w - Widgets.markerWidth - Layout.fieldLabel
        let isEdited = screen.editing == field
        Widgets.field(
            s,
            rect: rect,
            y: rect.y,
            label: field.label,
            value: isEdited ? DraftLine.value(screen.draft.text, width: width) : SettingsValue(ctx: ctx).text(field),
            theme: theme,
            labelWidth: Layout.fieldLabel,
            selected: isSelected
        )
        let help = Style(fg: theme.faint, bg: theme.appBg)
        let room = max(0, rect.w - Self.helpIndent)
        s.text(rect.x + Self.helpIndent, rect.y + 1, field.help, help, limit: room)
    }
}
