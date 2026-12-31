import Foundation

/// Draws the picture of a type pixel by pixel. A changed colour applies to all its pixels.
final class PixelEditorScreen: Screen {
    private(set) var picture: PixelDrawing
    private(set) var focus = PixelEditorFocus.canvas
    private(set) var cursor = (x: 0, y: 0)
    /// The current colour.
    private(set) var selected = 0
    private(set) var prompt: PixelEditorPrompt?
    var draft = TypedDraft()
    private(set) var notice = Notice()
    var layout = PixelLayout()

    private let styleName: String
    private let onSaved: () -> Void
    private var file: PixelEditorFile
    /// Whether the current mouse stroke has its undo step.
    private var isStrokeRemembered = false

    init?(style: MapStyle, kind: MapElementKind, code: Int, onSaved: @escaping () -> Void) {
        guard let file = PixelEditorFile(style: style, kind: kind, code: code),
            let picture = PixelDrawing(file.section)
        else { return nil }
        self.picture = picture
        self.file = file
        self.onSaved = onSaved
        styleName = style.name
        if file.section.picture == nil {
            notice.say(t("started a pattern from this type's own colour — save to keep it"))
        }
    }

    var page: Page {
        let half = picture.showsNight ? t("night") : t("day")
        let subject = TypeMeaning.hex(file.section.code) + " · " + half + (picture.isDirty ? " ·" : "")
        return Page(styleName, subject: subject, keys: keys)
    }

    var wantsMouse: Bool { true }

    private var keys: [Hint] {
        if case .confirmDiscard? = prompt {
            return [Hint(key: "y", label: t("leave without saving")), Hint(key: "n", label: t("stay"))]
        }
        if let prompt { return draft.hints(isColour: prompt.isColour) }
        let change =
            (picture.canAddColour ? [Hint(key: "a", label: t("add colour"))] : [])
            + [Hint(key: "c", label: t("change colour"))]
        if focus == .palette {
            return [
                Hint(key: "↑↓", label: t("the colour you paint with")),
                Hint(key: Glyph.tab, label: t("back to the picture"))
            ] + change + [Hint(key: "esc", label: t("back"))]
        }
        return [
            Hint(key: "↑↓←→", label: t("move")),
            Hint(key: "space", label: t("paint")),
            Hint(key: Glyph.tab, label: t("choose a colour")),
            Hint(key: "i", label: t("pick"))
        ] + change
            + (picture.canResize ? [Hint(key: "s", label: t("size"))] : [])
            + (picture.canShowNight ? [Hint(key: "n", label: picture.showsNight ? t("day") : t("night"))] : [])
            + [
                Hint(key: "u", label: t("undo")),
                Hint(key: "^S", label: t("save")),
                Hint(key: "esc", label: t("back"))
            ]
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        PixelEditorView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let prompt { return answer(prompt, key) }

        switch key {
        case .mouse(let event): point(event)
        case .tab, .backTab:
            focus = focus == .canvas ? .palette : .canvas
            notice.clear()
        case .up where focus == .palette: select(selected - 1)
        case .down where focus == .palette: select(selected + 1)
        case .left where focus == .palette, .right where focus == .palette, .enter where focus == .palette:
            focus = .canvas
        case .up: move(0, -1)
        case .down: move(0, 1)
        case .left: move(-1, 0)
        case .right: move(1, 0)
        case .char(" "), .enter: tell(picture.paint(x: cursor.x, y: cursor.y, with: selected))
        case .char(let typed) where typed.isNumber:
            let index = (typed.wholeNumberValue ?? 1) - 1
            if picture.shown.palette.indices.contains(index) { selected = index }
        case .char(let typed): command(Keys.latin(typed))
        case .ctrl("s"): save()
        case .ctrl("c"):
            guard picture.isDirty else { return .quit }
            ask(.confirmDiscard(quitting: true))
        case .esc:
            guard picture.isDirty else { return .pop }
            ask(.confirmDiscard(quitting: false))
        default: break
        }
        return .none
    }

    private func command(_ letter: Character) {
        switch letter {
        case "i":
            let grid = PixelGrid(picture.shown)
            if let index = grid.rows[safe: cursor.y]?[safe: cursor.x] { selected = index }
        case "a": ask(.addColour)
        case "c": ask(.changeColour(index: selected))
        case "s" where picture.canResize: ask(.size)
        case "n" where picture.canShowNight: tell(picture.toggleNight())
        case "u":
            isStrokeRemembered = false
            tell(picture.undo())
        case "[": select(selected - 1)
        case "]": select(selected + 1)
        default: break
        }
    }

    // MARK: The cursor and the colour

    private func move(_ dx: Int, _ dy: Int) {
        let shown = picture.shown
        cursor = (max(0, min(shown.width - 1, cursor.x + dx)), max(0, min(shown.height - 1, cursor.y + dy)))
    }

    private func select(_ index: Int) {
        selected = max(0, min(picture.shown.palette.count - 1, index))
    }

    /// The new picture may be smaller and have fewer colours.
    private func tell(_ change: PixelChange) {
        switch change {
        case .none: break
        case .made(nil): notice.clear()
        case .made(let text?), .note(let text): notice.say(text)
        case .refused(let text): notice.say(text, error: true)
        }
        move(0, 0)
        select(selected)
    }

    /// A press paints a pixel or selects a colour, a drag paints.
    private func point(_ event: MouseEvent) {
        let pixel = layout.pixel(at: event, in: picture.shown)
        switch event.action {
        case .move: if let pixel { cursor = pixel }
        case .press, .drag:
            guard event.isPrimary else { return }
            if event.action == .press { isStrokeRemembered = false }
            if let pixel {
                cursor = pixel
                // The undo step is made at the first changed pixel.
                let change = picture.paint(x: pixel.x, y: pixel.y, with: selected, remembering: !isStrokeRemembered)
                if change.isMade { isStrokeRemembered = true }
                tell(change)
            } else if event.action == .press, let colour = layout.colour(at: event, in: picture.shown) {
                selected = colour
            }
        case .scrollUp: select(selected - 1)
        case .scrollDown: select(selected + 1)
        case .release: break
        }
    }

    // MARK: The prompts

    private func ask(_ prompt: PixelEditorPrompt) {
        self.prompt = prompt
        notice.clear()
        let shown = picture.shown
        switch prompt {
        case .addColour: draft.text = "#"
        case .changeColour(let index): draft.text = shown.palette[safe: index]?.colour ?? t("none")
        case .size: draft.text = "\(shown.width)x\(shown.height)"
        case .confirmDiscard: draft.clear()
        }
    }

    private func answer(_ prompt: PixelEditorPrompt, _ key: KeyEvent) -> Route {
        // Enter paints, so it does not answer the question.
        if case .confirmDiscard(let quitting) = prompt {
            switch YesNo.answer(key) {
            case .yes: return quitting ? .quit : .pop
            case .no: self.prompt = nil
            case .quit: return .quit
            case nil: break
            }
            return .none
        }
        switch draft.take(key, colours: prompt.isColour ? picture.shown.colours.compactMap { $0 } : nil) {
        case .typing: break
        case .accepted:
            apply(prompt)
            endPrompt()
        case .cancelled: endPrompt()
        case .quit:
            guard picture.isDirty else { return .quit }
            ask(.confirmDiscard(quitting: true))
        }
        return .none
    }

    private func endPrompt() {
        prompt = nil
        draft.clear()
    }

    private func apply(_ prompt: PixelEditorPrompt) {
        switch prompt {
        case .addColour:
            let change = picture.addColour(draft.text)
            if change.isMade { selected = picture.shown.palette.count - 1 }
            tell(change)
        case .changeColour(let index): tell(picture.changeColour(index, to: draft.text))
        case .size: tell(picture.resize(draft.text))
        case .confirmDiscard: break
        }
    }

    private func save() {
        let halves = picture.halves.joined
        do {
            try file.save(halves)
            picture.markSaved(halves)
            isStrokeRemembered = false
            onSaved()
            notice.say(t("saved"))
        } catch {
            notice.say(error.localizedDescription, error: true)
        }
    }
}
