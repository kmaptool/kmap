import Foundation

/// Imports a TYP into the library: from the Garmin folders of the volumes, or by a path.
final class ImportTypScreen: Screen {
    private(set) var mode: ImportTypMode = .found
    private(set) var candidates: [TypCandidate] = []
    private(set) var isScanning = true
    var filter = TypedFilter()
    private(set) var path = ""
    private(set) var notice = Notice()
    /// The TYPs of the library.
    private(set) var held = HeldTyps()

    private(set) var warning: Question<TypToImport>?
    private(set) var asking: Question<TypToImport>?
    private(set) var offering: Question<(img: URL, typ: URL)>?

    private var scan: Task<Void, Never>?

    var page: Page {
        Page(t("import a TYP"), subject: mode == .found ? nil : t("by path"), keys: keys)
    }

    private var keys: [Hint] {
        if let offering { return offering.footerHints }
        if let warning { return warning.footerHints }
        if let asking { return asking.footerHints }
        switch mode {
        case .found:
            return [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("import")),
                Hint(key: "abc", label: t("filter")),
                Hint(key: Glyph.tab, label: t("type a path")),
                Hint(key: "esc", label: t("back"))
            ]
        case .path:
            return [Hint(key: Glyph.enter, label: t("import"))]
                + (FilePicker.isAvailable ? [Hint(key: "^O", label: t("browse"))] : [])
                + [Hint(key: Glyph.tab, label: t("back to the list")), Hint(key: "esc", label: t("back"))]
        }
    }

    var matching: [TypCandidate] {
        filter.isEmpty
            ? candidates : candidates.filter { filter.matches([$0.name, $0.location, "\($0.familyID)"]) }
    }

    private var typedURL: URL? {
        let typed = path.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? nil : PathText.expand(typed)
    }

    /// The scan reads all volumes, so it runs in the background.
    func tick(_ ctx: AppContext) {
        guard scan == nil else { return }
        held = HeldTyps(in: TypLibrary.directory)
        let output = ctx.settings.settings.outputURL
        scan = Task.detached(priority: .utility) { [weak self] in
            let found = TypDiscovery.discover(excluding: output)
            guard !Task.isCancelled else { return }
            await self?.endScan(found)
        }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        ImportTypView(screen: self, theme: ctx.theme, frame: ctx.frame).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, map) = offering.take(key) {
            return answer == .confirmed ? .push(RecoverScreen(img: map.img, typ: map.typ)) : .none
        }
        if let (answer, file) = warning.take(key) {
            end(answer) { askAboutRights(file) }
            return .none
        }
        if let (answer, file) = asking.take(key) {
            end(answer) { copy(file.url) }
            return .none
        }
        switch key {
        case .tab, .backTab:
            mode = mode == .found ? .path : .found
            notice.clear()
            return .none
        case .ctrl("c"): return .quit
        default: return mode == .found ? choose(key) : type(key)
        }
    }

    private func endScan(_ found: [TypCandidate]) {
        candidates = found
        isScanning = false
    }

    private func leave() -> Route {
        scan?.cancel()
        return .pop
    }

    // MARK: The file

    private func choose(_ key: KeyEvent) -> Route {
        let matching = matching
        if filter.take(key, count: matching.count) { return .none }
        switch key {
        case .enter:
            if let candidate = matching[safe: filter.list.selected] { ask(about: candidate.url, candidate) }
        case .esc where !filter.clear(): return leave()
        default: break
        }
        return .none
    }

    private func type(_ key: KeyEvent) -> Route {
        switch key {
        case .ctrl("o"):
            let typed = typedURL.flatMap { FileTools.exists($0) ? $0 : nil }
            let wanted = FilePickerWanted.file(extensions: ["typ", "img"])
            if let file = FilePicker.choose(wanted, startingAt: typed, prompt: t("import a TYP")) {
                path = file.nativePath
                notice.clear()
            }
        case .enter:
            if let typedURL { ask(about: typedURL) }
        case .esc: return leave()
        default: _ = path.type(key)
        }
        return .none
    }

    // MARK: The questions

    private func ask(about url: URL, _ candidate: TypCandidate? = nil) {
        // Not a pipe or a device, which has no end.
        guard FileTools.isRegularFile(FileTools.resolvingLinks(url)) else {
            notice.say(t("%@: no such file", PathText.display(url)), error: true)
            return
        }
        // Before the fingerprint, which reads the whole file.
        let isImg = ImgContainer.isImg(url)
        guard isImg || TypInfo.read(url) != nil else {
            notice.say(t("%@ is neither a TYP nor a Garmin .img", url.lastPathComponent), error: true)
            return
        }
        if let name = held.exact[TypFingerprint.of(url)] {
            notice.say(t("already in the library as %@ · in styles: c copies it, o brings back the original", name))
            return
        }
        let file = TypToImport(url, candidate: candidate)
        if isImg {
            askAboutRights(file)
        } else {
            warning = Question(dialog: ImportTypDialogs.onlyDrawing(file), subject: file)
        }
    }

    private func askAboutRights(_ file: TypToImport) {
        asking = Question(dialog: ImportTypDialogs.rights(file), subject: file)
    }

    private func end(_ answer: Dialog.Outcome, confirmed: () -> Void) {
        switch answer {
        case .confirmed: confirmed()
        case .cancelled: notice.say(t("nothing was imported"))
        case .none: break
        }
    }

    private func copy(_ url: URL) {
        // Also after a refusal: a TYP that cannot be decoded is imported as it is.
        defer { held = HeldTyps(in: TypLibrary.directory) }
        do {
            let result = try TypImport.take(at: url)
            let isImg = ImgContainer.isImg(url)
            notice.say(Self.report(result, map: isImg ? url : nil))
            path = ""
            if isImg { offering = Question(dialog: ImportTypDialogs.recovery(from: url), subject: (url, result.url)) }
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
    }

    private static func report(_ result: ImportedTyp, map: URL?) -> String {
        var parts: [String] = []
        if let map { parts.append(t("lifted out of %@", map.lastPathComponent)) }
        if result.decompiled {
            parts.append(tn("decompiled %d element(s)", result.elements))
            if result.refused > 0 { parts.append(tn("%d not fully decoded — marked in the file", result.refused)) }
        }
        return (parts + ["→ \(PathText.display(result.url))"]).joined(separator: " · ")
    }
}
