import Foundation

/// Recovers the style of a map for the TYP extracted from it.
final class RecoverScreen: Screen {
    let run: RecoverSession
    private(set) var isSaved = false
    private(set) var leaving: Question<Route>?
    private(set) var notice = Notice()

    private let typ: URL

    init(img: URL, typ: URL) {
        run = RecoverSession(img: img)
        self.typ = typ
    }

    var page: Page { Page(t("recover the style"), keys: keys) }

    private var keys: [Hint] {
        if let offering = run.offering { return offering.footerHints }
        if let leaving { return leaving.footerHints }
        switch run.phase {
        case .intro: return [Hint(key: Glyph.enter, label: t("start")), Hint(key: "esc", label: t("back"))]
        case .running, .downloading: return [Hint(key: "esc", label: t("cancel"))]
        case .cancelled, .failed: return [Hint(key: "esc", label: t("back"))]
        case .done:
            return (isUnsaved ? [Hint(key: Glyph.enter, label: t("save"))] : [])
                + [Hint(key: "esc", label: isSaved ? t("back") : t("discard"))]
        }
    }

    private var isUnsaved: Bool { run.phase == .done && run.hasStyle && !isSaved }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        RecoverView(screen: self, theme: ctx.theme, frame: ctx.frame).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, regions) = run.offering.take(key) {
            switch answer {
            case .confirmed: run.download(regions, ctx)
            case .cancelled: run.decline()
            case .none: break
            }
            return .none
        }
        if let (answer, route) = leaving.take(key) { return answer == .confirmed ? route : .none }
        switch key {
        case .enter where run.phase == .intro: run.start(ctx)
        case .enter where isUnsaved: save()
        case .esc: return leave(by: .pop)
        case .ctrl("c"): return leave(by: .quit)
        default: break
        }
        return .none
    }

    /// Stops the work first. For an unsaved style there is a question.
    private func leave(by route: Route) -> Route {
        if run.isActive {
            run.cancel()
        } else if isUnsaved {
            leaving = RecoverQuestions.leave(route)
        } else {
            return route
        }
        return .none
    }

    private func save() {
        func name(_ url: URL) -> String { url.deletingPathExtension().lastPathComponent }
        do {
            let written = try RecoveredStyles().save(run.report?.style ?? "", to: typ)
            isSaved = true
            notice.say(
                written == typ
                    ? t("the look of this map is saved in %@", name(typ))
                    : t("%@ has changes and is kept; the recovered style is saved as %@", name(typ), name(written))
            )
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
    }
}
