import Foundation

final class IconDonorScreen: Screen {
    /// What a picture on disk is read at when nothing is being replaced.
    static let defaultIconSize = 20
    static let pictureExtensions = ["png", "jpg", "jpeg", "svg", "gif", "tif", "tiff", "bmp"]

    let kind: MapElementKind
    let target: TypSection?
    private let onPick: (XpmBlock) -> Void

    var stage: IconDonorStage = .style
    var styles: [MapStyle] = []
    var donorName = ""
    var donorSections: [TypSection] = []
    var list = ListState()
    var filter = TypedFilter()
    var message: String?
    var path = ""
    var loaded: IconImport.Result?

    init(kind: MapElementKind, target: TypSection?, onPick: @escaping (XpmBlock) -> Void) {
        self.kind = kind
        self.target = target
        self.onPick = onPick
    }

    var page: Page {
        let subject: String
        switch stage {
        case .style: subject = t("from which style")
        case .type: subject = donorName
        case .file: subject = t("from a file")
        }
        return Page(t("borrow a drawing"), subject: subject, keys: keys)
    }

    private var keys: [Hint] {
        switch stage {
        case .style:
            return [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("open")),
                Hint(key: "esc", label: t("back"))
            ]
        case .file:
            var hints = [Hint(key: Glyph.enter, label: loaded == nil ? t("load") : t("use this one"))]
            if FilePicker.isAvailable { hints.append(Hint(key: "^O", label: t("browse"))) }
            hints.append(Hint(key: Glyph.tab, label: t("back to the styles")))
            hints.append(Hint(key: "esc", label: t("back")))
            return hints
        case .type:
            return [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("use this one")),
                Hint(key: "abc", label: t("filter")),
                Hint(key: "esc", label: t("back to the list"))
            ]
        }
    }

    var wantedSize: Int { target?.picture?.width ?? Self.defaultIconSize }

    var visibleSections: [TypSection] {
        guard !filter.isEmpty else { return donorSections }
        return donorSections.filter { filter.matches([$0.hex, $0.englishLabel ?? "", $0.russianLabel ?? ""]) }
    }

    var sourceRowCount: Int { styles.count + 1 }

    func tick(_ ctx: AppContext) {
        guard styles.isEmpty else { return }
        styles = ctx.styles.availableStyles().filter { $0.typURL?.pathExtension.lowercased() == "txt" }
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        switch stage {
        case .style: return handleStyle(key)
        case .type: return handleType(key)
        case .file: return handleFile(key)
        }
    }

    private func handleStyle(_ key: KeyEvent) -> Route {
        if list.navigate(key, count: sourceRowCount) { return .none }
        switch key {
        case .tab, .backTab:
            toFile()
        case .enter:
            guard list.selected > 0 else {
                toFile()
                return .none
            }
            guard let style = styles[safe: list.selected - 1] else { return .none }
            open(style)
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func toFile() {
        guard kind == .point else {
            message = t("a picture file gives a point its icon — lines and areas borrow another style's drawing")
            return
        }
        stage = .file
        message = nil
    }

    private func open(_ style: MapStyle) {
        guard let url = style.typURL, let source = TypSource.read(url) else {
            message = t("%@ could not be read", style.name)
            return
        }
        donorName = style.name
        donorSections = source.sections(kind).filter { $0.picture != nil }
        stage = .type
        filter.reset()
        message = donorSections.isEmpty ? t("%1$@ has no %2$@ to lend", style.name, kind.plural) : nil
    }

    private func handleType(_ key: KeyEvent) -> Route {
        let shown = visibleSections
        if filter.take(key, count: shown.count) { return .none }
        switch key {
        case .enter:
            guard let picture = shown[safe: filter.list.selected]?.picture else { return .none }
            onPick(picture)
            return .pop
        case .esc:
            if filter.clear() { return .none }
            stage = .style
            list = ListState()
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    /// Loading and using a file are separate keystrokes, so the result is seen first.
    private func handleFile(_ key: KeyEvent) -> Route {
        switch key {
        case .ctrl("o"):
            if let chosen = FilePicker.choose(
                .file(extensions: Self.pictureExtensions),
                startingAt: nil,
                prompt: t("take an icon from a file")
            ) {
                path = chosen.nativePath
                loaded = nil
                message = nil
            }
        case .tab, .backTab:
            stage = .style
            message = nil
        case .backspace:
            if !path.isEmpty { path.removeLast(); loaded = nil }
        case .char(let c):
            path.append(c)
            loaded = nil
        case .paste(let text):
            path += text.replacingOccurrences(of: "\n", with: "")
            loaded = nil
        case .enter:
            if let loaded {
                onPick(loaded.block)
                return .pop
            }
            load()
        case .esc:
            stage = .style
            message = nil
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func load() {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        // A picture file is read square, which only a point's icon may be: a pattern is
        // 32 wide and a line at most 31 high, so those come from another style's drawing.
        guard kind == .point else {
            loaded = nil
            message = t("a picture file gives a point its icon — lines and areas borrow another style's drawing")
            return
        }
        do {
            loaded = try IconImport.load(Paths.expand(trimmed), size: wantedSize)
            message = nil
        } catch {
            loaded = nil
            message = error.localizedDescription
        }
    }
}
