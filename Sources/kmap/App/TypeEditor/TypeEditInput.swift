import Foundation

extension TypeEditScreen {
    private static let readOnlyNote = "this style is read-only — take an editable copy first"
    private static let mostStyleColours = 48

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, picture) = replacing.take(key) {
            if answer == .confirmed { apply(picture) }
            return .none
        }
        if picker != nil { return handlePicker(key) }
        if editing != nil { return handleEditing(key) }

        let fields = self.fields
        if list.navigate(key, count: fields.count) { return .none }
        switch key.command {
        case .left, .char("h"): onNight = false
        case .right, .char("l"): onNight = true
        case .enter:
            // Another program may have changed the file, and the field may be gone.
            let shown = fields[safe: list.selected]?.id
            reload()
            guard let field = self.fields[safe: list.selected], field.id == shown else { return .none }
            switch field {
            case .picture: return borrowDrawing()
            case .drawPicture: return drawPicture()
            case .addNight: addNightPicture()
            case .fontStyle: cycleFontStyle()
            default: begin(field)
            }
        case .esc: return .pop
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func borrowDrawing() -> Route {
        guard document.isEditable else {
            say(t(Self.readOnlyNote), error: true)
            return .none
        }
        return .push(
            IconDonorScreen(kind: kind, target: section) { [weak self] picture in
                guard let self else { return }
                guard self.section?.picture != nil else { return self.apply(picture) }
                self.replacing = Question(
                    dialog: Dialog(
                        title: t("Replace the drawing"),
                        body: [
                            t(
                                "%@ keeps no copy of the drawing it has now: once replaced, it is gone.",
                                TypeMeaning.hex(self.code)
                            )
                        ],
                        confirm: t("replace"),
                        cancel: t("cancel")
                    ),
                    subject: picture
                )
            }
        )
    }

    private func drawPicture() -> Route {
        guard document.isEditable else {
            say(t(Self.readOnlyNote), error: true)
            return .none
        }
        guard
            let editor = PixelEditorScreen(
                style: style,
                kind: kind,
                code: code,
                onSaved: { [weak self] in self?.reload() }
            )
        else {
            if let file = document.sourceURL, !FileTools.exists(file) {
                say(TypLibraryError.notFound(PathText.display(file)).localizedDescription, error: true)
            } else {
                say(t("there is no drawing here to edit — borrow one first"), error: true)
            }
            return .none
        }
        return .push(editor)
    }

    private func apply(_ picture: XpmBlock) {
        guard let url = document.sourceURL else { return }
        do {
            var night = false
            try TypLibrary.edit(url) { source in
                let edited = try TypPictureEdit.setPicture(in: source, kind: kind, code: code, to: picture)
                // An old night picture would show the old icon after dark, so the new drawing
                // replaces it.
                night = kind == .point && source.section(.point, code)?.nightXpm != nil
                guard night else { return edited }
                return try TypPictureEdit.setPicture(
                    in: TypSource.parse(edited),
                    kind: kind,
                    code: code,
                    to: picture,
                    tag: "NightXpm"
                )
            }
            reload()
            say(
                t(
                    "drawing replaced — %@, %@",
                    "\(picture.width)×\(picture.height)",
                    tn("%d colour(s)", picture.declaredColours)
                ) + (night ? " · " + t("the night picture too, in these colours") : "")
            )
        } catch {
            reload()
            say(error.localizedDescription, error: true)
        }
    }

    private func addNightColours() {
        guard document.isEditable, let url = document.sourceURL else {
            say(t(Self.readOnlyNote), error: true)
            return
        }
        do {
            try TypLibrary.edit(url) { try TypNightEdit.addNightColours(in: $0, kind: kind, code: code) }
            reload()
            say(t("night colours added, the same as day to start — now change them"))
        } catch {
            reload()
            say(error.localizedDescription, error: true)
        }
    }

    private func addNightPicture() {
        guard document.isEditable, let url = document.sourceURL else {
            say(t(Self.readOnlyNote), error: true)
            return
        }
        do {
            try TypLibrary.edit(url) { try TypNightEdit.addNightPicture(in: $0, code: code) }
            reload()
            say(t("night version added, drawn the same — now change its colours"))
        } catch {
            reload()
            say(error.localizedDescription, error: true)
        }
    }

    /// The cursor stays on the field.
    private func reload() {
        let shown = fields[safe: list.selected]?.id
        document = document.reloaded()
        let fields = self.fields
        if let at = fields.firstIndex(where: { $0.id == shown }) { list.jump(to: at, count: fields.count) }
        onEdited()
    }

    private func begin(_ field: Field) {
        guard document.isEditable else {
            say(t(Self.readOnlyNote), error: true)
            return
        }
        guard let section else { return }
        switch field {
        case .picture, .drawPicture, .addNight, .fontStyle:
            return
        case .colourPair(_, let day, let night):
            guard let slot = onNight ? night : day else {
                // No night pair yet: the block grows from 2 colours to 4.
                addNightColours()
                return
            }
            draft = slot.colour ?? t("none")
        case .labelColour:
            draft = (onNight ? section.nightLabelColour : section.dayLabelColour) ?? t("none")
        case .label(let language, _):
            draft = section.label(language: language) ?? ""
        }
        editing = field
        message = nil
    }

    private func handleEditing(_ key: KeyEvent) -> Route {
        switch key {
        case .backspace: if !draft.isEmpty { draft.removeLast() }
        case .paste(let text): draft += text.replacingOccurrences(of: "\n", with: "")
        case .esc: editing = nil; draft = ""
        case .enter: apply()
        case .ctrl("p"):
            switch editing {
            case .colourPair?, .labelColour?:
                picker = ColourPicker(start: draft, palette: styleColours())
            default: break
            }
        case .char(let c): draft.append(c)
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func handlePicker(_ key: KeyEvent) -> Route {
        guard var open = picker else { return .none }
        switch open.handle(key) {
        case .chose(let colour):
            draft = colour
            picker = nil
        case .cancelled:
            picker = nil
        case .none:
            picker = open
        }
        return .none
    }

    /// Rewrites the line of this field alone.
    private func apply() {
        guard let field = editing, let url = document.sourceURL else { return }
        let value = draft.trimmingCharacters(in: .whitespaces)

        do {
            let change: (TypSource) throws -> String
            switch field {
            case .picture, .drawPicture, .addNight, .fontStyle:
                return
            case .labelColour:
                change = { [kind, code, onNight] in
                    try TypLabelEdit.setLabelColour(
                        in: $0,
                        kind: kind,
                        code: code,
                        night: onNight,
                        to: ColourWord.isNone(value) ? nil : value
                    )
                }
            case .colourPair(_, let day, let night):
                guard let slot = onNight ? night : day else { return }
                change = { [kind, code] in
                    // Written by its place in the palette, where another program may have put another colour.
                    guard $0.section(kind, code)?.colourSlots.contains(slot) == true else {
                        throw TypLibraryError.failed(
                            t("%@ was changed by another program — the edit was not saved", url.lastPathComponent)
                        )
                    }
                    return try TypColourEdit.setColour(
                        in: $0,
                        kind: kind,
                        code: code,
                        colourIndex: slot.index,
                        to: ColourWord.isNone(value) ? nil : value,
                        tag: slot.tag
                    )
                }
            case .label(let language, _):
                change = { [kind, code] in
                    try TypLabelEdit.setLabel(in: $0, kind: kind, code: code, language: language, to: value)
                }
            }
            try TypLibrary.edit(url, change)
            reload()
            say(t("saved"))
            editing = nil
            draft = ""
        } catch {
            reload()
            say(error.localizedDescription, error: true)
            if !isThere(field) {
                editing = nil
                draft = ""
            }
        }
    }

    /// Whether the row is still there with its colour. The rows of a file that is gone stay, as it
    /// may come back.
    private func isThere(_ field: Field) -> Bool {
        guard let now = fields.first(where: { $0.id == field.id }) else { return false }
        guard case .colourPair(_, let day, let night) = field, case .colourPair(_, let dayNow, let nightNow) = now
        else { return true }
        return onNight ? night == nightNow : day == dayNow
    }

    /// The font sizes that the compiler accepts, in a circle.
    private func cycleFontStyle() {
        guard document.isEditable, let url = document.sourceURL, let section else {
            say(t(Self.readOnlyNote), error: true)
            return
        }
        let styles = TypeEditScreen.fontStyles
        let current = styles.firstIndex(of: section.fontStyle ?? "") ?? 0
        let next = styles[(current + 1) % styles.count]
        do {
            try TypLibrary.edit(url) {
                try TypLabelEdit.setFontStyle(in: $0, kind: kind, code: code, to: next.isEmpty ? nil : next)
            }
            reload()
            say(next.isEmpty ? t("font style left to the device") : t("font style: %@", next))
        } catch {
            reload()
            say(error.localizedDescription, error: true)
        }
    }

    /// Most-used first.
    private func styleColours() -> [String] {
        guard let source = document.source else { return [] }
        var tally: [String: Int] = [:]
        for section in source.sections {
            for entry in (section.xpm?.palette ?? []) + (section.dayXpm?.palette ?? [])
                + (section.nightXpm?.palette ?? [])
            {
                guard let colour = entry.colour else { continue }
                tally[colour.uppercased(), default: 0] += 1
            }
            for colour in [section.dayLabelColour, section.nightLabelColour] {
                guard let colour else { continue }
                tally[colour.uppercased(), default: 0] += 1
            }
        }
        // Ties by colour, so that the row does not change between frames.
        return tally.sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .prefix(Self.mostStyleColours).map(\.key)
    }

    private func say(_ text: String, error: Bool = false) {
        message = text
        messageIsError = error
    }
}
