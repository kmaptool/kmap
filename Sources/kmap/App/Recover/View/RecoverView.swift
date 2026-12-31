import Foundation

@MainActor
struct RecoverView {
    let screen: RecoverScreen
    let theme: Theme
    let frame: Int

    private var run: RecoverSession { screen.run }

    /// Of the save, or else of the last failed reading.
    private var notice: Notice {
        var notice = screen.notice
        if notice.text == nil, let failure = run.failure { notice.say(failure, error: true) }
        return notice
    }

    func draw(into s: Surface, rect: Rect) {
        switch run.phase {
        case .intro: drawIntro(into: s, rect: rect)
        case .running, .downloading: RecoverProgressView(run: run, theme: theme, frame: frame).draw(into: s, rect: rect)
        case .cancelled:
            Paragraph.draw(t("cancelled — nothing was kept"), theme.warn, into: s, rect: rect, y: rect.y, theme: theme)
        case .failed:
            let text = t("it did not work out") + ": " + (run.failure ?? "")
            Paragraph.draw(text, theme.danger, into: s, rect: rect, y: rect.y, theme: theme)
        case .done:
            guard let report = run.report else { break }
            RecoverResultView(report: report, theme: theme).draw(into: s, rect: rect, notice)
        }
        run.offering?.render(into: s, rect: rect, theme: theme)
        screen.leaving?.render(into: s, rect: rect, theme: theme)
    }

    private func drawIntro(into s: Surface, rect: Rect) {
        let what = t(
            "A TYP records how type codes are drawn. It does not record which code this map used for a forest or a trunk road."
        )
        let how = t(
            "kmap works that out from the map itself: every element is looked"
                + " up in OSM data by its geometry, and the code it was drawn with"
                + " is tied to the thing it stands for."
        )
        let result = t(
            "What comes out is kept with the imported TYP, and every build"
                + " with that style applies it — the map comes out looking the way"
                + " the original did."
        )
        var y = rect.y
        for text in [what, how, result] {
            y = Paragraph.draw(text, theme.text, into: s, rect: rect, y: y, theme: theme) + 1
        }
        let time = t("Reading the whole map takes a few minutes; you can stop it at any point.")
        y = Paragraph.draw(time, theme.faint, into: s, rect: rect, y: y, theme: theme) + 1
        s.text(rect.x, y, t("map") + ": " + run.img.lastPathComponent, Style(fg: theme.dim, bg: theme.appBg))
    }
}
