import Foundation

/// Copies a drawing from another style, or an icon from a picture file.
final class IconDonorScreen: Screen {
    /// Without an icon to replace.
    private static let defaultIconSize = 20

    /// The section to change.
    let target: TypSection?
    private(set) var stage: IconDonorStage = .styles
    /// Nil before the first frame.
    private(set) var styles: [MapStyle]?
    /// The first row is for the picture file.
    private(set) var list = ListState()
    private(set) var donor: (name: String, sections: [TypSection]) = ("", [])
    var filter = TypedFilter()
    private(set) var file = IconDonorFile()
    private(set) var message: String?

    private let kind: MapElementKind
    private let onPick: (XpmBlock) -> Void

    init(kind: MapElementKind, target: TypSection?, onPick: @escaping (XpmBlock) -> Void) {
        self.kind = kind
        self.target = target
        self.onPick = onPick
    }

    var page: Page {
        let subject =
            switch stage {
            case .styles: t("from which style")
            case .types: donor.name
            case .file: t("from a file")
            }
        return Page(t("borrow a drawing"), subject: subject, keys: keys)
    }

    private var keys: [Hint] {
        switch stage {
        case .styles:
            return [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("open")),
                Hint(key: "esc", label: t("back"))
            ]
        case .types:
            return [
                Hint(key: "↑↓", label: t("move")),
                Hint(key: Glyph.enter, label: t("use this one")),
                Hint(key: "abc", label: t("filter")),
                Hint(key: "esc", label: t("back to the list"))
            ]
        case .file: return file.hints
        }
    }

    /// The side of an imported icon.
    var iconSize: Int { target?.picture?.width ?? Self.defaultIconSize }

    var matching: [TypSection] {
        guard !filter.isEmpty else { return donor.sections }
        return donor.sections.filter { filter.matches([$0.hex, $0.englishLabel ?? "", $0.russianLabel ?? ""]) }
    }

    func tick(_ ctx: AppContext) {
        guard styles == nil else { return }
        // Only a text source has readable drawings.
        styles = ctx.styles.availableStyles().filter { $0.typURL?.pathExtension.lowercased() == "txt" }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        switch stage {
        case .styles: IconDonorStylesView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
        case .types: IconDonorTypesView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
        case .file: IconDonorFileView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
        }
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if key == .ctrl("c") { return .quit }
        switch stage {
        case .styles: return chooseStyle(key)
        case .types: return chooseType(key)
        case .file: return type(key)
        }
    }

    private func pick(_ picture: XpmBlock) -> Route {
        onPick(picture)
        return .pop
    }

    // MARK: Another style

    private func chooseStyle(_ key: KeyEvent) -> Route {
        let styles = styles ?? []
        if list.navigate(key, count: styles.count + 1) { return .none }
        switch key {
        case .tab, .backTab: openFile()
        case .enter where list.selected == 0: openFile()
        case .enter:
            if let style = styles[safe: list.selected - 1] { open(style) }
        case .esc: return .pop
        default: break
        }
        return .none
    }

    private func open(_ style: MapStyle) {
        guard let source = style.typURL.flatMap({ TypSource.read($0) }) else {
            message = t("%@ could not be read", style.name)
            return
        }
        donor = (style.name, source.sections(kind).filter { $0.picture != nil })
        stage = .types
        filter.reset()
        message = donor.sections.isEmpty ? t("%1$@ has no %2$@ to lend", style.name, kind.plural) : nil
    }

    private func chooseType(_ key: KeyEvent) -> Route {
        let matching = matching
        if filter.take(key, count: matching.count) { return .none }
        switch key {
        case .enter: return matching[safe: filter.list.selected]?.picture.map(pick) ?? .none
        case .esc where !filter.clear(): leaveStage()
        default: break
        }
        return .none
    }

    private func leaveStage() {
        stage = .styles
        message = nil
    }

    // MARK: A picture file

    private func openFile() {
        guard kind == .point else {
            message = t("a picture file gives a point its icon — lines and areas borrow another style's drawing")
            return
        }
        stage = .file
        message = nil
    }

    private func type(_ key: KeyEvent) -> Route {
        switch file.take(key, size: iconSize) {
        case .typing: break
        case .accepted(let picture): return pick(picture)
        case .cancelled: leaveStage()
        }
        return .none
    }
}
