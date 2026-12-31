import Foundation

@MainActor
struct TypeEditView {
    /// Below the pictures.
    private static let leastListRows = 8

    let screen: TypeEditScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let warning = Style(fg: theme.warn, bg: theme.appBg)
        guard let section = screen.section else {
            s.text(rect.x, rect.y, t("this TYP has no section for %@", TypeMeaning.hex(screen.code)), warning)
            return
        }
        // At 1 row per pixel where there is room.
        let wanted = (section.picture?.height ?? 0) + 3
        let room = max(rect.h / 3, min(wanted, rect.h - Self.leastListRows))
        let (day, night) = pictures(of: section)
        var y = TypeSamples(section: section, day: day, night: night, theme: theme)
            .draw(into: s, rect: rect, room: room)

        if !screen.document.isEditable, y < rect.maxY {
            s.text(rect.x, y, t("read-only — press ^F on the style screen for an editable copy"), warning)
            y += 2
        }
        drawFields(of: section, into: s, rect: rect, y: y)
        screen.notice.draw(into: s, rect: rect, theme: theme)
        screen.draft.picker?.render(into: s, rect: rect, theme: theme)
    }

    private func drawFields(of section: TypSection, into s: Surface, rect: Rect, y: Int) {
        let fields = screen.fields
        let columns = TypeEditColumns(width: rect.w - 1)
        var y = y
        let hasPairs = fields.contains { if case .colourPair = $0 { true } else { false } }
        if hasPairs, y < rect.maxY {
            let faint = Style(fg: theme.faint, bg: theme.appBg)
            s.text(rect.x + columns.dayX, y, t("day"), faint)
            s.text(rect.x + columns.nightX, y, t("night"), faint)
            y += 1
        }

        // The last row is for the message, the last column for the scroll hint.
        let height = max(1, rect.maxY - y - 1)
        let window = screen.list.window(count: fields.count, visible: height)
        let width = fields.count > height ? rect.w - 1 : rect.w
        for (row, index) in window.enumerated() {
            let isSelected = index == screen.list.selected
            TypeFieldRow(
                field: fields[index],
                section: section,
                columns: columns,
                isSelected: isSelected,
                onNight: screen.onNight,
                draft: isSelected && screen.editing != nil ? screen.draft.text : nil,
                theme: theme
            ).draw(into: s, rect: Rect(x: rect.x, y: y + row, w: width, h: 1))
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: y, w: rect.w, h: height),
            offset: screen.list.offset,
            count: fields.count,
            visible: height,
            theme: theme
        )
    }

    /// With the typed colour.
    private func pictures(of section: TypSection) -> (day: XpmBlock?, night: XpmBlock?) {
        guard case .colourPair(_, let day, let night)? = screen.editing?.field,
            let slot = screen.onNight ? night : day, let typed = TypedColour(screen.draft.text)
        else { return (section.picture, section.nightPicture) }
        // The night picture of a point is a block of its own.
        if slot.tag == "NightXpm" {
            return (section.picture, section.nightXpm?.replacingColour(at: slot.index, with: typed.value))
        }
        let picture = section.picture?.replacingColour(at: slot.index, with: typed.value)
        return (picture, section.nightPicture(of: picture))
    }
}
