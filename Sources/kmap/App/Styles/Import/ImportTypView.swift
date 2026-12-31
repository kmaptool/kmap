import Foundation

@MainActor
struct ImportTypView {
    let screen: ImportTypScreen
    let theme: Theme
    let frame: Int

    private var faint: Style { Style(fg: theme.faint, bg: theme.appBg) }

    func draw(into s: Surface, rect: Rect) {
        let explanation = t(
            "kmap works with a copy in its own folder and does not touch the "
                + "original again. The style keeps working even if the source file "
                + "was on a removable drive."
        )
        let top = Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let body = Rect(x: rect.x, y: top, w: rect.w, h: rect.maxY - top)
        switch screen.mode {
        case .path: drawPath(into: s, rect: body)
        case .found: drawFound(into: s, rect: body)
        }
        screen.notice.draw(into: s, rect: rect, theme: theme)
        screen.asking?.render(into: s, rect: rect, theme: theme)
        screen.warning?.render(into: s, rect: rect, theme: theme)
        screen.offering?.render(into: s, rect: rect, theme: theme)
    }

    private func drawPath(into s: Surface, rect: Rect) {
        let text = Style(fg: theme.text, bg: theme.appBg)
        s.text(rect.x, rect.y, t("Path to a .typ or a Garmin .img:"), text)
        let row = Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: 1)
        DraftLine.draw(s, "", draft: screen.path, rect: row, labelStyle: text, theme: theme)
        let note = t("A .img has its TYP lifted out here — there is no need to unpack it first. `~` is expanded.")
        Paragraph.draw(s, note, x: rect.x, y: rect.y + 3, width: rect.w, style: faint)
    }

    private func drawFound(into s: Surface, rect: Rect) {
        let isScanning = screen.isScanning
        let found = screen.matching
        let scanned = t("%d of %d", found.count, screen.candidates.count)
        let top = screen.filter.drawHeader(
            into: s,
            trailing: isScanning ? t("%@ searching your drives…", String(Widgets.spinner(frame))) : scanned,
            trailingStyle: isScanning ? Style(fg: theme.dim, bg: theme.appBg) : faint,
            rect: rect,
            y: rect.y,
            theme: theme
        )
        guard !found.isEmpty else {
            let isNothing = screen.candidates.isEmpty
            let nothing =
                isNothing ? t("nothing found — press ⇥ and type a path instead") : screen.filter.nothingMatches
            s.text(rect.x, top, isScanning ? t("looking…") : nothing, faint)
            return
        }

        let height = max(1, rect.maxY - top - 2)
        for (row, index) in screen.filter.list.window(count: found.count, visible: height).enumerated() {
            let area = Rect(x: rect.x, y: top + row, w: rect.w - 1, h: 1)
            draw(found[index], into: s, rect: area, isSelected: index == screen.filter.list.selected)
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: top, w: rect.w, h: height),
            offset: screen.filter.list.offset,
            count: found.count,
            visible: height,
            theme: theme
        )
    }

    private func draw(_ candidate: TypCandidate, into s: Surface, rect: Rect, isSelected: Bool) {
        let holding = screen.held.holding(of: candidate)
        let isHeld = if case .exact = holding { true } else { false }
        let trailing =
            switch holding {
            case .exact: t("in library")
            case .family: t("family %d already here", candidate.familyID)
            case .none: Fmt.bytes(candidate.size)
            }
        Widgets.row(
            s,
            rect: rect,
            y: rect.y,
            text: candidate.name + "  ·  " + t("family %d", candidate.familyID) + "  ·  " + candidate.location,
            trailing: trailing,
            theme: theme,
            selected: isSelected,
            // Different TYPs may have 1 family id.
            dimmed: isHeld,
            leading: candidate.isEmbedded ? "img " : "typ ",
            leadingColor: candidate.isEmbedded ? theme.accentDim : nil
        )
    }
}
