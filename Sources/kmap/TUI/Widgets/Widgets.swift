import Foundation

/// The pieces every screen is built from: bars, rows, fields, the scroll hint and the
/// log pane. Popups, the header and pictures are in the files beside this one.
enum Widgets {
    /// The cells a progress bar keeps for its percentage.
    private static let percentWidth = 5
    /// The label column of a field unless the screen says otherwise.
    static let fieldLabelWidth = 16
    /// The cells a row's selection marker takes.
    static let markerWidth = 2

    /// A single-line bar, filled from the left, with the percentage after it.
    static func progressBar(
        _ s: Surface,
        x: Int,
        y: Int,
        width: Int,
        fraction: Double?,
        theme: Theme,
        fillColor: Color? = nil,
        bg: Color? = nil
    ) {
        guard width > 4 else { return }
        let barWidth = width - percentWidth
        let color = fillColor ?? theme.accent
        let ground = bg ?? theme.appBg

        guard let fraction else {
            // Indeterminate: a dim rule and no percentage.
            s.hline(x, y, barWidth, Glyph.barEmpty, Style(fg: theme.rule(on: ground), bg: ground))
            s.text(x + barWidth + 1, y, "  ·  ", Style(fg: theme.faint(on: ground), bg: ground))
            return
        }

        let clamped = max(0, min(1, fraction))
        let filled = Int((Double(barWidth) * clamped).rounded())
        s.hline(x, y, filled, Glyph.barFill, Style(fg: color, bg: ground))
        s.hline(x + filled, y, barWidth - filled, Glyph.barEmpty, Style(fg: theme.rule(on: ground), bg: ground))
        s.text(x + barWidth + 1, y, Fmt.percent(clamped), Style(fg: theme.dim, bg: ground))
    }

    /// A label/value row with the label in a fixed left column.
    static func field(
        _ s: Surface,
        rect: Rect,
        y: Int,
        label: String,
        value: String,
        theme: Theme,
        labelWidth: Int = fieldLabelWidth,
        valueStyle: Style? = nil,
        selected: Bool = false
    ) {
        let bg = selected ? theme.selectionBg : theme.appBg
        if selected {
            s.fill(Rect(x: rect.x, y: y, w: rect.w, h: 1), Style(fg: theme.text, bg: bg))
        }
        s.text(rect.x, y, marker(selected), Style(fg: theme.accent, bg: bg))
        s.text(
            rect.x + markerWidth,
            y,
            label,
            Style(fg: selected ? theme.text : theme.dim, bg: bg),
            limit: labelWidth
        )
        let vx = rect.x + markerWidth + labelWidth
        let style = valueStyle ?? Style(fg: selected ? theme.selectionFg : theme.text, bg: bg)
        let onGround = style.with(fg: theme.shade(style.fg, on: bg), bg: bg)
        s.text(vx, y, truncate(value, to: max(0, rect.maxX - vx)), onGround)
    }

    /// A selectable list row with an optional right-aligned trailing value.
    static func row(
        _ s: Surface,
        rect: Rect,
        y: Int,
        text: String,
        trailing: String? = nil,
        theme: Theme,
        selected: Bool,
        dimmed: Bool = false,
        leading: String = "",
        leadingColor: Color? = nil
    ) {
        let bg = selected ? theme.selectionBg : theme.appBg
        s.fill(Rect(x: rect.x, y: y, w: rect.w, h: 1), Style(fg: theme.text, bg: bg))
        s.text(rect.x, y, marker(selected), Style(fg: theme.accent, bg: bg))

        var x = rect.x + markerWidth
        if !leading.isEmpty {
            x = s.text(x, y, leading, Style(fg: theme.shade(leadingColor ?? theme.faint, on: bg), bg: bg))
        }

        let trailingWidth = trailing.map { $0.count + 2 } ?? 0
        let available = max(0, rect.maxX - x - trailingWidth)
        let fg = dimmed ? theme.faint(on: bg) : (selected ? theme.selectionFg : theme.text)
        s.text(x, y, truncate(text, to: available), Style(fg: fg, bg: bg, bold: selected))

        if let trailing {
            s.textRight(rect.maxX, y, trailing, Style(fg: theme.dim, bg: bg))
        }
    }

    /// The mark in front of the selected row, and the blank in front of the others.
    static func marker(_ selected: Bool) -> String {
        selected ? "\(Glyph.arrowRight) " : "  "
    }

    /// A list's rows: `rect`, or 2 cells short of it when the list scrolls.
    static func rowsBeside(scrollBarOf rect: Rect, count: Int, visible: Int) -> Rect {
        drawsScrollBar(count: count, visible: visible)
            ? Rect(x: rect.x, y: rect.y, w: max(0, rect.w - 2), h: rect.h) : rect
    }

    /// Whether `scrollHint` draws a bar for `count` entries with `visible` on screen.
    static func drawsScrollBar(count: Int, visible: Int) -> Bool { count > visible && visible > 1 }

    /// A scroll position indicator drawn in the right margin.
    ///
    /// - Parameter rowHeight: terminal rows per entry, so the track covers the list rather
    ///   than the entry count.
    static func scrollHint(
        _ s: Surface,
        rect: Rect,
        offset: Int,
        count: Int,
        visible: Int,
        theme: Theme,
        rowHeight: Int = 1
    ) {
        guard drawsScrollBar(count: count, visible: visible) else { return }
        let step = max(1, rowHeight)
        let trackHeight = visible * step
        // Whole entries, so the thumb starts and ends on an entry's first row.
        let thumbHeight = max(step, trackHeight * visible / count / step * step)
        let maxOffset = max(1, count - visible)
        let thumbTop = (trackHeight - thumbHeight) * offset / maxOffset / step * step
        let x = rect.maxX - 1
        for i in 0..<trackHeight {
            let inThumb = i >= thumbTop && i < thumbTop + thumbHeight
            s.put(
                x,
                rect.y + i,
                inThumb ? Glyph.thumb : Glyph.track,
                Style(fg: inThumb ? theme.dim : theme.rule, bg: theme.appBg)
            )
        }
    }

    /// The rolling output pane, showing the last `rect.h` lines less `scrollOffset`.
    static func logPane(
        _ s: Surface,
        rect: Rect,
        lines: [LogEvent],
        theme: Theme,
        scrollOffset: Int = 0
    ) {
        guard rect.h > 0, rect.w > 0 else { return }
        let end = lines.count - Self.logScroll(scrollOffset, lines: lines.count, height: rect.h)
        let start = max(0, end - rect.h)
        for (i, line) in lines[start..<end].enumerated() {
            let y = rect.y + i
            let (prefix, style) = logMark(line, theme: theme)
            let x = s.text(rect.x, y, prefix, style)
            s.text(x, y, line.text, style, limit: max(0, rect.maxX - x))
        }
    }

    /// How far back a log pane can be scrolled: until its first line is at the top, and
    /// no further, or the lines would drain away from the bottom one by one.
    static func logScroll(_ asked: Int, lines: Int, height: Int) -> Int {
        min(max(0, asked), max(0, lines - height))
    }

    /// A scroll offset carried over lines that arrived since `newest` was the last one: a
    /// pane scrolled back keeps the lines being read in place, and only one at the bottom
    /// follows the log. By sequence number, since a full ring keeps its length.
    static func logScroll(_ offset: Int, holding lines: [LogEvent], after newest: Int?) -> Int {
        guard offset > 0, let newest else { return offset }
        return offset + lines.reversed().prefix { $0.seq > newest }.count
    }

    /// The mark and colour of a log line: what kind of thing it is first, how much it
    /// matters where the kind says nothing.
    private static func logMark(_ line: LogEvent, theme: Theme) -> (String, Style) {
        switch (line.kind, line.severity) {
        case (.step, _): return ("\(Glyph.arrowRight) ", Style(fg: theme.accent, bg: theme.appBg))
        case (.ok, _): return ("\(Glyph.check) ", Style(fg: theme.ok, bg: theme.appBg))
        case (_, .warn): return ("! ", Style(fg: theme.warn, bg: theme.appBg))
        case (_, .error): return ("\(Glyph.cross) ", Style(fg: theme.danger, bg: theme.appBg))
        case (.output, _): return ("  ", Style(fg: theme.faint, bg: theme.appBg))
        case (.plain, _): return ("  ", Style(fg: theme.dim, bg: theme.appBg))
        }
    }
}
