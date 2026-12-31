import Foundation

@MainActor
struct StyleDetailView {
    private static let summaryRows = 2

    let screen: StyleDetailScreen
    let theme: Theme

    private var document: StyleDocument { screen.document }
    private var faint: Style { Style(fg: theme.faint, bg: theme.appBg) }

    private var facts: String {
        // The summary of a library style already has the family and the kind of the TYP.
        let isInSummary = if case .importedTYP = document.style.origin { true } else { false }
        let facts = [
            isInSummary ? nil : t("family %d", document.familyID),
            t("product %d", document.productID),
            document.codePage.map { t("code page") + " \($0)" },
            isInSummary ? nil : kind
        ]
        return facts.compactMap(\.self).joined(separator: "  ·  ")
    }

    private var kind: String {
        switch document.availability {
        case .source: document.isEditable ? t("editable source") : t("read-only source")
        case .binary: t("compiled TYP")
        case .none, .missing, .unreadable: t("no TYP")
        }
    }

    private var readOnlyReason: String {
        let isShipped = document.style.origin == .builtin || document.sourceURL == nil
        return isShipped
            ? t(
                "This is kmap's own TYP, and its working copy is rewritten from the shipped "
                    + "one whenever a build finds the two differ — an edit here would be undone "
                    + "without a word. Press ^F for an editable copy in your TYP library."
            )
            : t(
                "This file is outside kmap's TYP library, which is the only place kmap writes "
                    + "a TYP. Press ^F for an editable copy."
            )
    }

    private var unreadableReason: String {
        let file = document.sourceURL.map { PathText.display($0) } ?? ""
        return switch document.availability {
        case .binary:
            t(
                "This TYP is compiled. Its identity reads fine, but its sections "
                    + "cannot be opened yet: mkgmap compiles source into a TYP and offers no way "
                    + "back, so decoding one is work kmap has to do itself. Until then the file "
                    + "can still be built with — it is simply not editable here."
            )
        case .missing: t("%@: no such file", file)
        case .unreadable: t("%@ could not be decoded", file)
        case .none:
            t(
                "This style ships no TYP. The device draws every type its own way, "
                    + "so there is nothing here to edit."
            )
        case .source: ""
        }
    }

    func draw(into s: Surface, rect: Rect) {
        // The list keeps its rows, with a blank one and a rule over it and the message under it.
        let messageRows = screen.notice.text == nil ? 0 : 1
        let kept = screen.rows.isEmpty ? 0 : screen.rows.count + 2 + messageRows
        let text = Rect(x: rect.x, y: rect.y, w: rect.w, h: max(1, rect.h - kept))
        var y = drawIdentity(into: s, rect: text) + 1
        if document.isReadable {
            let coverage = StyleCoverageView(document: document, theme: theme)
            if !document.isEditable {
                // Cut before the coverage is, as the footer has the key too.
                let area = Rect(x: text.x, y: text.y, w: text.w, h: max(1, text.h - coverage.rowCount - 1))
                let end = Paragraph.draw(readOnlyReason, theme.warn, into: s, rect: area, y: y, theme: theme)
                if end > y { y = end + 1 }
            }
            let end = coverage.draw(into: s, rect: text, y: y)
            if end > y { y = end + 1 }
            let list = Rect(x: rect.x, y: rect.y, w: rect.w, h: rect.h - messageRows)
            y = drawRows(into: s, rect: list, y: min(y, text.maxY + 1)) + 1
        } else {
            y = Paragraph.draw(unreadableReason, theme.dim, into: s, rect: text, y: y, theme: theme)
        }
        // Under the rows, or over the last one on a full screen.
        let last = max(rect.y, min(y, rect.maxY - 1))
        screen.notice.draw(into: s, rect: Rect(x: rect.x, y: last, w: rect.w, h: 1), theme: theme)
    }

    /// - Returns: the row after.
    private func drawIdentity(into s: Surface, rect: Rect) -> Int {
        let style = document.style
        let x = s.text(rect.x, rect.y, style.name, Style(fg: theme.strong, bg: theme.appBg, bold: true))
        if screen.isDefault { s.text(x + 2, rect.y, t("default"), Style(fg: theme.ok, bg: theme.appBg)) }
        var y = rect.y + 1
        for line in wrapText(t(style.summary), width: rect.w).prefix(Self.summaryRows) where y < rect.maxY {
            s.text(rect.x, y, line, faint)
            y += 1
        }
        y = Paragraph.draw(facts, theme.dim, into: s, rect: rect, y: y, theme: theme)
        let file = document.sourceURL.map { PathText.display($0) }
        let map = screen.sourceMap.map { t("from map %@", $0.lastPathComponent) }
        for line in [file, map].compactMap(\.self) where y < rect.maxY {
            s.text(rect.x, y, truncate(line, to: rect.w), faint)
            y += 1
        }
        return y
    }

    /// - Returns: the row after.
    private func drawRows(into s: Surface, rect: Rect, y top: Int) -> Int {
        let rule = Style(fg: theme.rule, bg: theme.appBg)
        s.sectionRule(rect, top, t("edit"), labelStyle: Style(fg: theme.dim, bg: theme.appBg), ruleStyle: rule)
        let rows = screen.rows, height = max(1, rect.maxY - top - 1)
        let area = Rect(x: rect.x, y: top + 1, w: rect.w, h: height)
        let line = Widgets.rowsBeside(scrollBarOf: area, count: rows.count, visible: height)
        let window = screen.list.window(count: rows.count, visible: height)
        for (at, index) in window.enumerated() {
            let trailing =
                switch rows[index] {
                case .kind(let kind): tn("%d section(s)", document.coverage(kind).styled)
                case .drawOrder: tn("%d entries", document.source?.drawOrder.count ?? 0)
                }
            Widgets.row(
                s,
                rect: Rect(x: line.x, y: area.y + at, w: line.w, h: 1),
                y: area.y + at,
                text: rows[index].label,
                trailing: trailing,
                theme: theme,
                selected: index == screen.list.selected
            )
        }
        Widgets.scrollHint(
            s,
            rect: area,
            offset: screen.list.offset,
            count: rows.count,
            visible: height,
            theme: theme
        )
        return area.y + window.count
    }
}
