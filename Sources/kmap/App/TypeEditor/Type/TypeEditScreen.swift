import Foundation

/// Edits 1 type: its colours, drawing and names. Each change is saved at once.
final class TypeEditScreen: Screen {
    private static let mostStyleColours = 48

    let kind: MapElementKind
    let code: Int

    private(set) var document: StyleDocument
    var list = ListState()
    private(set) var editing: TypeFieldEdit?
    var draft = TypedDraft()
    private(set) var onNight = false
    /// The drawing to replace the current one with, which cannot be recovered.
    private(set) var replacing: Question<XpmBlock>?
    private(set) var notice = Notice()

    private let style: MapStyle
    private let onEdited: () -> Void

    init(style: MapStyle, kind: MapElementKind, code: Int, onEdited: @escaping () -> Void) {
        self.style = style
        self.kind = kind
        self.code = code
        self.onEdited = onEdited
        document = StyleDocument.load(style)
    }

    var page: Page { Page(style.name, subject: TypeMeaning.hex(code), keys: keys) }
    var section: TypSection? { document.source?.section(kind, code) }
    var fields: [TypeEditField] { section.map(TypeEditField.all) ?? [] }

    private var styleColours: [String] {
        document.source.map { UsedColours.of($0, limit: Self.mostStyleColours) } ?? []
    }

    private var keys: [Hint] {
        if let replacing { return replacing.footerHints }
        if let editing { return draft.hints(isColour: editing.field.isColour) }
        var hints = [Hint(key: "↑↓", label: t("move"))]
        if case .colourPair = fields[safe: list.selected] {
            hints.append(Hint(key: "←→", label: t("day / night")))
        }
        return hints + [Hint(key: Glyph.enter, label: t("change")), Hint(key: "esc", label: t("back"))]
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        TypeEditView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        replacing?.render(into: s, rect: rect, theme: ctx.theme)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, picture) = replacing.take(key) {
            if answer == .confirmed { replacePicture(with: picture) }
            return .none
        }
        if let editing { return type(key, into: editing) }
        if list.navigate(key, count: fields.count) { return .none }
        switch key.command {
        case .left, .char("h"): onNight = false
        case .right, .char("l"): onNight = true
        case .enter: return open()
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    // MARK: The fields

    private func open() -> Route {
        // Another program may have changed the file, and the field may be gone.
        let shown = fields[safe: list.selected]?.id
        reload()
        guard let field = fields[safe: list.selected], field.id == shown, let section else { return .none }
        guard let change = editableSection() else { return .none }
        switch field {
        case .picture: return borrowPicture()
        case .drawPicture: return drawPicture()
        case .addNight:
            save {
                try change.addNightPicture()
                return t("night version added, drawn the same — now change its colours")
            }
        case .fontStyle:
            save {
                let style = try change.setNextFontStyle(after: section.fontStyle)
                return style.map { t("font style: %@", $0) } ?? t("font style left to the device")
            }
        case .colourPair(_, _, night: nil) where onNight:
            save {
                try change.addNightColours()
                return t("night colours added, the same as day to start — now change them")
            }
        case .colourPair, .labelColour, .label:
            if let edit = TypeFieldEdit(field, isNight: onNight, in: section) { begin(edit) }
        }
        return .none
    }

    private func editableSection() -> TypeSectionChange? {
        do {
            return TypeSectionChange(url: try document.editableURL(), kind: kind, code: code)
        } catch {
            notice.say(error.localizedDescription, error: true)
            return nil
        }
    }

    private func begin(_ edit: TypeFieldEdit) {
        editing = edit
        draft.text = edit.start
        notice.clear()
    }

    private func endTyping() {
        editing = nil
        draft.clear()
    }

    private func type(_ key: KeyEvent, into edit: TypeFieldEdit) -> Route {
        switch draft.take(key, colours: edit.field.isColour ? styleColours : nil) {
        case .typing: break
        case .accepted: apply(edit)
        case .cancelled: endTyping()
        case .quit: return .quit
        }
        return .none
    }

    /// The text stays for a correction, unless another program has changed the value.
    private func apply(_ edit: TypeFieldEdit) {
        guard let change = editableSection() else { return }
        let isSaved = save {
            try edit.write(draft.text, to: change)
            return t("saved")
        }
        if isSaved || section.map(edit.isCurrent) != true { endTyping() }
    }

    // MARK: The drawing

    private func borrowPicture() -> Route {
        .push(
            IconDonorScreen(kind: kind, target: section) { [weak self] picture in
                guard let self else { return }
                guard section?.picture != nil else { return replacePicture(with: picture) }
                let dialog = Dialog(
                    title: t("Replace the drawing"),
                    body: [
                        t(
                            "%@ keeps no copy of the drawing it has now: once replaced, it is gone.",
                            TypeMeaning.hex(code)
                        )
                    ],
                    confirm: t("replace"),
                    cancel: t("cancel")
                )
                replacing = Question(dialog: dialog, subject: picture)
            }
        )
    }

    private func drawPicture() -> Route {
        let editor = PixelEditorScreen(
            style: style,
            kind: kind,
            code: code,
            onSaved: { [weak self] in self?.reload() }
        )
        if let editor { return .push(editor) }
        if !notice.sayMissing(document.style.missingFile) {
            notice.say(t("there is no drawing here to edit — borrow one first"), error: true)
        }
        return .none
    }

    private func replacePicture(with picture: XpmBlock) {
        guard let change = editableSection() else { return }
        save {
            let night = try change.setPicture(picture, over: TypePictures(section))
            let size = "\(picture.width)×\(picture.height)"
            return t("drawing replaced — %@, %@", size, tn("%d colour(s)", picture.declaredColours))
                + (night ? " · " + t("the night picture too, in these colours") : "")
        }
    }

    // MARK: The file

    /// The file is read again after a refusal too.
    /// - Parameter change: returns the message for the last row.
    @discardableResult
    private func save(_ change: () throws -> String) -> Bool {
        do {
            let said = try change()
            reload()
            notice.say(said)
            return true
        } catch {
            reload()
            notice.say(error.localizedDescription, error: true)
            return false
        }
    }

    /// The cursor stays on its field.
    private func reload() {
        let shown = fields[safe: list.selected]?.id
        document = document.reloaded()
        let fields = fields
        if let at = fields.firstIndex(where: { $0.id == shown }) { list.jump(to: at, count: fields.count) }
        onEdited()
    }
}
