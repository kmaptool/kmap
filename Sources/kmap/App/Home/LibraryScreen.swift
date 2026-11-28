import Foundation

/// The maps kmap has produced, in the output folder.
final class LibraryScreen: Screen {
    var page: Page { Page(t("library"), keys: keys) }

    private var keys: [Hint] {
        if pendingDelete != nil {
            return [Hint(key: "y", label: t("delete")), Hint(key: "n", label: t("keep it"))]
        }
        var hints = [Hint(key: "↑↓", label: t("move"))]
        if Platform.canReveal { hints.append(Hint(key: "o", label: Platform.revealLabel())) }
        hints += [
            Hint(key: "d", label: t("delete")),
            Hint(key: "r", label: t("rescan")),
            Hint(key: "esc", label: t("back"))
        ]
        return hints
    }

    private var files: [URL] = []
    /// Each file's size and date, read once a scan: drawn every frame, asked of the disk once.
    private var details: [URL: (bytes: Int64, modified: String)] = [:]
    private var list = ListState()
    private var message: String?
    private var pendingDelete: URL?
    private var scanned = false

    func tick(_ ctx: AppContext) {
        guard !scanned else { return }
        scanned = true
        rescan(ctx)
    }

    /// Newest first.
    private func rescan(_ ctx: AppContext) {
        let found = BuiltMaps.outputs(under: ctx.settings.settings.outputURL)
            .map { (url: $0, modified: FileTools.modified(of: $0)) }
            .sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
        files = found.map(\.url)
        details = Dictionary(
            found.map { ($0.url, (FileTools.treeSize(of: $0.url), $0.modified.map { Fmt.timestamp($0) } ?? "")) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// The name, under its build folder where it has one.
    private func displayName(_ url: URL, root: URL) -> String {
        let parent = url.deletingLastPathComponent()
        guard parent.path != root.path else { return url.lastPathComponent }
        return parent.lastPathComponent + "/" + url.lastPathComponent
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let target = pendingDelete {
            switch YesNo.answer(key) {
            case .yes:
                pendingDelete = nil
                delete(target, ctx)
            case .no:
                pendingDelete = nil
                message = nil
            case .quit: return .quit
            case nil: break
            }
            return .none
        }
        if list.navigate(key, count: files.count) { return .none }
        switch key.command {
        case .char("r"): rescan(ctx); message = tn("%d map(s)", files.count)
        case .char("o"):
            guard let file = files[safe: list.selected] else { return .none }
            message =
                Reveal.show(file)
                ? t("revealed %@", file.lastPathComponent) : t("no file manager to show %@ in", Paths.display(file))
        case .char("d"):
            guard let file = files[safe: list.selected] else { return .none }
            pendingDelete = file
            message = t("delete %@? it cannot be undone  (y/n)", file.lastPathComponent)
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func delete(_ target: URL, _ ctx: AppContext) {
        // Not under a build writing into the same folder.
        let folder = target.deletingLastPathComponent()
        Paths.ensure(Paths.locks)
        // Held, not gone ahead without it: this removes a map.
        guard let held = HeldLock(trying: BuildPipeline.lock(BuildPipeline.outputLockPrefix, for: folder)) else {
            message = t("another build is writing into %@ — wait for it to end, or stop it", Paths.display(folder))
            return
        }
        guard held.isHeld else {
            message = t(
                "kmap cannot open its lock files in %@, so it cannot tell whether a build writes there",
                Paths.display(Paths.locks)
            )
            return
        }
        defer { withExtendedLifetime(held) {} }
        do {
            try FileTools.remove(target)
            message = t("deleted")
        } catch {
            message = t("could not delete: %@", error.localizedDescription)
        }
        rescan(ctx)
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let theme = ctx.theme
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        var y = rect.y
        s.text(rect.x, y, Paths.display(ctx.settings.settings.outputURL), Style(fg: theme.dim, bg: theme.appBg))
        y += 1
        s.hline(rect.x, y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        y += 1

        if files.isEmpty {
            s.text(rect.x, y + 1, t("no maps built yet"), faint)
            s.paragraph(
                t(
                    "Build one from the main menu. Finished maps land here as .img files; "
                        + "copy one to Garmin/ on the device or its SD card to install it."
                ),
                x: rect.x,
                y: y + 3,
                width: rect.w,
                style: faint
            )
            return
        }

        let listHeight = max(1, rect.maxY - y - 3)
        let listTop = y
        for index in list.window(count: files.count, visible: listHeight) {
            let file = files[index]
            let detail = details[file] ?? (0, "")
            let trailing = "\(Fmt.bytes(detail.bytes))   \(detail.modified)"
            // Cut in the middle: 2 maps of 1 long folder differ in the file's name.
            let room = rect.w - 1 - Widgets.markerWidth - trailing.count - 2
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: y, w: rect.w - 1, h: 1),
                y: y,
                text: truncateMiddle(displayName(file, root: ctx.settings.settings.outputURL), to: room),
                trailing: trailing,
                theme: theme,
                selected: index == list.selected
            )
            y += 1
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: listTop, w: rect.w, h: listHeight),
            offset: list.offset,
            count: files.count,
            visible: listHeight,
            theme: theme
        )

        if let message {
            s.text(
                rect.x,
                rect.maxY - 1,
                truncateMiddle(message, to: rect.w),
                Style(fg: pendingDelete != nil ? theme.danger : theme.dim, bg: theme.appBg)
            )
        }
    }
}
