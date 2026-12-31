import Foundation

@MainActor
struct RecipeFormView {
    private static let buttonWidth = 28
    private static let buttonInk = Color.xterm(233)

    let form: RecipeForm
    let ctx: AppContext

    private var theme: Theme { ctx.theme }

    func draw(into s: Surface, rect whole: Rect) {
        let fields = form.fields
        let layout = RecipeFormLayout(fields: fields)
        // The last row is for the message, if any.
        let height = form.message == nil ? whole.h : max(1, whole.h - 1)
        let rect = Rect(x: whole.x, y: whole.y, w: whole.w, h: height)
        form.list.clamp(count: fields.count, visible: fields.count)
        let selected = form.selectedField
        form.scroll = layout.scroll(from: form.scroll, showing: selected, visible: height)

        let rowsRect = Widgets.rowsBeside(scrollBarOf: rect, count: layout.count, visible: height)
        let values = RecipeFieldValue(
            form: form,
            hasOwnPlans: !ctx.settings.settings.zoomPlans.isEmpty,
            width: rowsRect.w - Widgets.markerWidth - Layout.fieldLabel
        )
        for field in fields {
            guard let y = row(of: field, in: layout, rect) else { continue }
            if field == .build || field == .save {
                drawButton(field, into: s, rect: rowsRect, y: y, isSelected: field == selected)
                continue
            }
            Widgets.field(
                s,
                rect: rowsRect,
                y: y,
                label: field.label,
                value: values.text(field),
                theme: theme,
                labelWidth: Layout.fieldLabel,
                valueStyle: values.style(field, theme: theme),
                selected: field == selected
            )
        }
        Widgets.scrollHint(s, rect: rect, offset: form.scroll, count: layout.count, visible: height, theme: theme)

        if let message = form.message {
            let y = max(rect.y, min(whole.maxY - 1, rect.y + layout.count - form.scroll + 1))
            s.text(rect.x + 2, y, truncateMiddle(message, to: rect.w - 2), Style(fg: theme.warn, bg: theme.appBg))
        }
    }

    /// Over the panel beside the form.
    func drawPicker(into s: Surface, rect: Rect) {
        guard let picker = form.picker,
            let y = row(of: picker.field, in: RecipeFormLayout(fields: form.fields), rect)
        else { return }
        Widgets.optionList(s, within: rect, anchorRow: y, options: picker.options, at: picker.at, theme: theme)
    }

    /// - Returns: nil off screen.
    private func row(of field: RecipeField, in layout: RecipeFormLayout, _ rect: Rect) -> Int? {
        guard let row = layout.rows[field] else { return nil }
        let y = rect.y + row - form.scroll
        return (rect.y..<rect.maxY).contains(y) ? y : nil
    }

    private func drawButton(_ field: RecipeField, into s: Surface, rect: Rect, y: Int, isSelected: Bool) {
        let bg = isSelected ? theme.accent : theme.raisedBg
        let ink = isSelected ? Self.buttonInk : theme.text
        let box = Rect(x: rect.x, y: y, w: min(Self.buttonWidth, rect.w), h: 1)
        s.fill(box, Style(fg: ink, bg: bg))
        s.text(box.x + 2, y, field == .build ? t("Build map") : t("Save profile"), Style(fg: ink, bg: bg, bold: true))
        s.textRight(box.maxX - 2, y, Glyph.enter, Style(fg: ink, bg: bg))
    }
}
