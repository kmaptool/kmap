import Foundation

/// The new code of the rule: a list of the known ones, or a typed code.
@MainActor
struct ReassignTargetView {
    /// A device shows a card only for points in this range.
    private static let poiCards = 0x2900...0x30ff
    private static let hexWidth = 8
    private static let nameWidth = 26
    private static let notesHeight = 6

    let screen: ReassignScreen
    let theme: Theme

    private var faint: Style { Style(fg: theme.faint, bg: theme.appBg) }

    func draw(into s: Surface, rect: Rect) {
        var y = rect.y
        if let rule = screen.chosen {
            let dim = Style(fg: theme.dim, bg: theme.appBg)
            let off = t("off %@", TypeMeaning.hex(screen.code))
            let x = s.text(rect.x, y, t("moving") + " ", dim)
            let condition = truncate(rule.condition, to: max(0, rect.maxX - x - Text.cellWidth(off) - 1))
            s.text(x, y, condition, Style(fg: theme.text, bg: theme.appBg))
            s.textRight(rect.maxX, y, off, dim)
            y += 1
        }
        let rest = Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - y)
        if screen.isTyping { drawTyped(into: s, rect: rest) } else { drawList(into: s, rect: rest) }
    }

    private func drawTyped(into s: Surface, rect: Rect) {
        let text = Style(fg: theme.text, bg: theme.appBg)
        s.text(rect.x, rect.y, t("New type code:"), text)
        let draft = screen.typed.text
        let row = Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: 1)
        DraftLine.draw(s, "", draft: draft, rect: row, labelStyle: text, theme: theme)
        if let target = GarminTypeNumber.parse(draft) {
            drawNotes(on: GarminTypeNumber.spelled(target, for: screen.kind), into: s, rect: rect, y: rect.y + 3)
        } else {
            s.text(rect.x, rect.y + 3, t("written the way the rule files write it, such as 0x2f01"), faint)
        }
    }

    private func drawList(into s: Surface, rect: Rect) {
        let targets = screen.targets
        let top = screen.filter.drawHeader(
            into: s,
            trailing: tn("%d known code(s)", targets.count),
            trailingStyle: faint,
            rect: rect,
            y: rect.y,
            theme: theme
        )
        guard !targets.isEmpty else {
            s.text(rect.x, top, t("nothing matches — press ⇥ to type a code instead"), faint)
            return
        }
        let height = max(1, rect.maxY - top - Self.notesHeight - 1)
        let window = screen.filter.list.window(count: targets.count, visible: height)
        for (row, index) in window.enumerated() {
            let area = Rect(x: rect.x, y: top + row, w: rect.w - 1, h: 1)
            draw(targets[index], into: s, rect: area, isSelected: index == screen.filter.list.selected)
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: top, w: rect.w, h: height),
            offset: screen.filter.list.offset,
            count: targets.count,
            visible: height,
            theme: theme
        )
        guard let selected = targets[safe: screen.filter.list.selected] else { return }
        let bottom = top + window.count
        s.hline(rect.x, bottom, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        drawNotes(on: selected.code, into: s, rect: rect, y: bottom + 1)
    }

    private func draw(_ row: StyleTypeRow, into s: Surface, rect: Rect, isSelected: Bool) {
        let bg = isSelected ? theme.selectionBg : theme.appBg
        let faint = Style(fg: theme.faint(on: bg), bg: bg)
        s.fill(rect, Style(fg: theme.text, bg: bg))
        s.text(rect.x, rect.y, Widgets.marker(isSelected), Style(fg: theme.accent, bg: bg))
        var x = rect.x + Widgets.markerWidth
        s.text(x, rect.y, row.hex, row.isStyled ? Style(fg: theme.text, bg: bg) : faint)
        x += Self.hexWidth
        let name = truncate(row.name(preferringRussian: true), to: Self.nameWidth)
        s.text(x, rect.y, name, Style(fg: theme.text, bg: bg, bold: isSelected))
        x += Self.nameWidth
        let note = row.isStyled ? "" : t("device default")
        let room = max(0, rect.maxX - x - Text.cellWidth(note) - 2)
        s.text(x, rect.y, truncate(row.tags.joined(separator: ", "), to: room), faint)
        s.textRight(rect.maxX, rect.y, note, Style(fg: theme.warn, bg: bg))
    }

    /// The behaviour of the code on a device, and its current features.
    private func drawNotes(on code: Int, into s: Surface, rect: Rect, y: Int) {
        let row = screen.rows.first { $0.code == code }
        var notes: [(String, Color)] = []
        if screen.kind == .point, !Self.poiCards.contains(code) {
            let text = t("outside the POI range 0x2900–0x30ff — the device will draw it but show no card for it")
            notes.append((text, theme.danger))
        }
        if row?.isStyled != true {
            notes.append((t("this TYP has no section for it — the device draws its own idea"), theme.warn))
        }
        if let row, !row.tags.isEmpty {
            notes.append((t("already carries") + ": " + row.tags.joined(separator: ", "), theme.dim))
        }
        for (at, (text, tone)) in notes.enumerated() where y + at < rect.maxY {
            s.text(rect.x, y + at, truncate(text, to: rect.w), Style(fg: tone, bg: theme.appBg))
        }
    }
}
