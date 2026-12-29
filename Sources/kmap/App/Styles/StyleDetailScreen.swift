import Foundation

final class StyleDetailScreen: Screen {
    /// Where the TYP was extracted from, while it is there.
    let recoverableMap: URL?
    /// Read again before each screen it opens: the one before may have saved.
    private(set) var document: StyleDocument
    var list = ListState()

    private(set) var messageIsError = false
    var isDefault = false
    private var openedOther = false

    init(style: MapStyle) {
        document = StyleDocument.load(style)
        if case .importedTYP(let typ) = style.origin {
            recoverableMap = TypImportLog.source(of: typ)
        } else {
            recoverableMap = nil
        }
    }

    var page: Page { Page(document.style.name, keys: keys) }

    private var keys: [Hint] {
        var hints = [Hint(key: "↑↓", label: t("move")), Hint(key: Glyph.enter, label: t("open"))]
        if !document.isEditable, document.isReadable {
            hints.append(Hint(key: "^F", label: t("editable copy")))
        }
        if !isDefault { hints.append(Hint(key: "d", label: t("make default"))) }
        if recoverableMap != nil { hints.append(Hint(key: "r", label: t("recover from its map"))) }
        hints.append(Hint(key: "esc", label: t("back")))
        return hints
    }

    var message: String? { didSet { messageIsError = false } }

    var rows: [StyleDetailRow] {
        guard document.isReadable else { return [] }
        return MapElementKind.allCases.map(StyleDetailRow.kind) + [.drawOrder]
    }

    func tick(_ ctx: AppContext) {
        isDefault = StyleCatalog.isID(ctx.settings.settings.defaultStyleID, of: document.style)
        if openedOther {
            openedOther = false
            document = StyleDocument.load(document.style)
        }
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        let rows = self.rows
        if list.navigate(key, count: rows.count) { return .none }
        switch key.command {
        case .enter:
            let selected = rows[safe: list.selected]
            if selected != nil {
                document = StyleDocument.load(document.style)
                openedOther = true
            }
            switch selected {
            case .kind(let kind): return .push(TypeBrowserScreen(document: document, kind: kind))
            case .drawOrder: return .push(DrawOrderScreen(document: document))
            case nil: return .none
            }
        case .char("d"):
            switch ctx.settings.update({ $0.defaultStyleID = document.style.id }) {
            case .success: message = t("%@ is now the default", document.style.name)
            case .failure(let error):
                message = t("could not save the settings: %@", error.localizedDescription)
                messageIsError = true
            }
        case .ctrl("f"):
            return adopt()
        case .char("r"):
            guard let img = recoverableMap, let typ = document.sourceURL else { return .none }
            openedOther = true
            return .push(RecoverScreen(img: img, typ: typ))
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    /// A build writes a built-in again, so an edit needs a copy in the library.
    private func adopt() -> Route {
        guard let text = document.source?.text, !document.isEditable else { return .none }
        do {
            let landed = try TypLibrary.adopt(source: text, named: document.style.name, from: document.style.typURL)
            guard let style = StyleCatalog.libraryStyle(at: landed) else {
                message = t("copied to %@", PathText.display(landed))
                return .none
            }
            return .replace(StyleDetailScreen(style: style))
        } catch {
            message = error.localizedDescription
            messageIsError = true
            return .none
        }
    }
}
