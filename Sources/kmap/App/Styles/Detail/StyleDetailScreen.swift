import Foundation

/// A style: its TYP, its coverage and the ways to edit it.
final class StyleDetailScreen: Screen {
    private(set) var document: StyleDocument
    /// The map with the original TYP, while it exists.
    let sourceMap: URL?
    var list = ListState()
    private(set) var isDefault = false
    private(set) var notice = Notice()

    /// Another screen may have changed the file.
    private var isStale = false

    init(style: MapStyle) {
        document = StyleDocument.load(style)
        sourceMap = if case .importedTYP(let typ) = style.origin { TypImportLog.source(of: typ) } else { nil }
    }

    var page: Page { Page(document.style.name, keys: keys) }

    private var keys: [Hint] {
        let canCopy = !document.isEditable && document.isReadable
        return [Hint(key: "↑↓", label: t("move")), Hint(key: Glyph.enter, label: t("open"))]
            + (canCopy ? [Hint(key: "^F", label: t("editable copy"))] : [])
            + (isDefault ? [] : [Hint(key: "d", label: t("make default"))])
            + (sourceMap == nil ? [] : [Hint(key: "r", label: t("recover from its map"))])
            + [Hint(key: "esc", label: t("back"))]
    }

    var rows: [StyleDetailRow] { document.isReadable ? StyleDetailRow.all : [] }

    func tick(_ ctx: AppContext) {
        isDefault = StyleCatalog.isID(ctx.settings.settings.defaultStyleID, of: document.style)
        if isStale { reload() }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        StyleDetailView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if list.navigate(key, count: rows.count) { return .none }
        switch key.command {
        case .enter:
            guard let row = rows[safe: list.selected] else { return .none }
            reload()
            switch row {
            case .kind(let kind): return open(TypeBrowserScreen(document: document, kind: kind))
            case .drawOrder: return open(DrawOrderScreen(document: document))
            }
        case .char("d"):
            if notice.sayMissing(document.style.missingFile) { break }
            ctx.settings.update { $0.defaultStyleID = document.style.id }
            if !notice.sayUnsaved(ctx.settings) { notice.say(t("%@ is now the default", document.style.name)) }
        case .ctrl("f"): return adopt()
        case .char("r"):
            guard let sourceMap, let typ = document.sourceURL else { return .none }
            return open(RecoverScreen(img: sourceMap, typ: typ))
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func open(_ screen: Screen) -> Route {
        isStale = true
        return .push(screen)
    }

    private func reload() {
        isStale = false
        document = StyleDocument.load(document.style)
    }

    /// Copies the style into the library.
    private func adopt() -> Route {
        guard let text = document.source?.text, !document.isEditable else { return .none }
        let style = document.style
        do {
            let copy = try TypLibrary.adopt(source: text, named: style.name, from: style.typURL)
            if let own = StyleCatalog.libraryStyle(at: copy) { return .replace(StyleDetailScreen(style: own)) }
            notice.say(t("copied to %@", PathText.display(copy)))
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
        return .none
    }
}
