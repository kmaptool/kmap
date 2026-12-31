import Foundation

final class BuildScreen: Screen {
    let pipeline: BuildPipeline
    var log = BuildLog()

    private var isStarted = false

    init(pipeline: BuildPipeline) {
        self.pipeline = pipeline
    }

    var page: Page {
        let recipe = pipeline.recipe
        let others = recipe.extraRegions.isEmpty ? "" : " +\(recipe.extraRegions.count)"
        return Page(t("build"), subject: recipe.region.name + others, keys: keys)
    }

    private var keys: [Hint] {
        let snapshot = pipeline.snapshot()
        let scroll = Hint(key: "↑↓", label: t("scroll log"))
        let detail = Hint(key: "v", label: log.showsDetail ? t("hide detail") : t("detail"))
        guard snapshot.finished else { return [Hint(key: "^C", label: t("cancel build")), scroll, detail] }
        return [Hint(key: Glyph.enter, label: t("done"))]
            + (snapshot.isSuccess ? [] : [Hint(key: "esc", label: t("back to the map's settings"))])
            + (FileReveal.isAvailable ? [Hint(key: "o", label: FileReveal.label())] : [])
            + [Hint(key: "l", label: t("library")), scroll, detail]
    }

    func tick(_ ctx: AppContext) {
        guard !isStarted else { return }
        isStarted = true
        pipeline.start()
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        BuildView(screen: self, theme: ctx.theme, frame: ctx.frame)
            .draw(pipeline.snapshot(), into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        switch key.command {
        case .up, .char("k"): log.move(by: 1)
        case .down, .char("j"): log.move(by: -1)
        case .pageUp: log.move(by: ListState.pageStep)
        case .pageDown: log.move(by: -ListState.pageStep)
        case .home: log.goToStart()
        case .end: log.goToEnd()
        case .char("v"): log.toggleDetail()
        default:
            let snapshot = pipeline.snapshot()
            if snapshot.finished { return leave(snapshot, key.command) }
            // No other key leaves a running build, as there is no way back to it.
            if key == .ctrl("c") { pipeline.cancel() }
        }
        return .none
    }

    private func leave(_ snapshot: BuildSnapshot, _ key: KeyEvent) -> Route {
        switch key {
        case .ctrl("c"): return .quit
        case .enter: return .popToRoot
        case .esc: return snapshot.isSuccess ? .popToRoot : .pop
        case .char("l"): return .replace(LibraryScreen())
        case .char("o"):
            if let first = snapshot.outputs.first { Reveal.show(first.url) }
        default: break
        }
        return .none
    }
}
