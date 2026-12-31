import Foundation

/// Moves a rule to another type code. Starts from the code of the rule, or from a free code that
/// gets the rule of a feature.
final class ReassignScreen: Screen {
    let document: StyleDocument
    let kind: MapElementKind
    /// The current code of the rule.
    private(set) var code: Int
    /// The code the screen was opened for, if free.
    let freeCode: Int?
    var stage: ReassignStage
    private(set) var chosen: TypeRule?
    private(set) var isTyping = false
    private(set) var typed = TextPrompt()
    var filter = TypedFilter()
    private(set) var notice = Notice()
    private(set) lazy var rows = document.rows(kind)

    private let onReassigned: () -> Void

    init(document: StyleDocument, kind: MapElementKind, code: Int, onReassigned: @escaping () -> Void) {
        self.document = document
        self.kind = kind
        self.code = code
        freeCode = nil
        stage = .rule
        self.onReassigned = onReassigned
    }

    init(document: StyleDocument, kind: MapElementKind, bindingTo target: Int, onReassigned: @escaping () -> Void) {
        self.document = document
        self.kind = kind
        code = target
        freeCode = target
        stage = .source
        self.onReassigned = onReassigned
    }

    var page: Page {
        let subject =
            switch stage {
            case .source: t("which feature")
            case .rule: t("which rule")
            case .target: t("where to")
            }
        return Page(t("reassign"), subject: subject, keys: keys)
    }

    private var keys: [Hint] {
        let move = Hint(key: "↑↓", label: t("move")), back = Hint(key: "esc", label: t("back"))
        let filter = Hint(key: "abc", label: t("filter"))
        switch stage {
        case .source: return [move, Hint(key: Glyph.enter, label: t("choose")), filter, back]
        case .rule: return [move, Hint(key: Glyph.enter, label: t("choose")), back]
        case .target:
            let other = Hint(key: Glyph.tab, label: isTyping ? t("back to the list") : t("type a code"))
            return [move, Hint(key: Glyph.enter, label: t("reassign")), filter, other, back]
        }
    }

    var rules: [TypeRule] { document.rules?.meaning(kind, code)?.rules ?? [] }

    /// The features whose rules can move to the free code.
    var sources: [StyleTypeRow] { matching(rows.filter { $0.isEmitted && $0.code != freeCode }) }

    var targets: [StyleTypeRow] { matching(rows.filter { $0.code != code }) }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        ReassignView(screen: self, theme: ctx.theme).draw(into: s, rect: rect)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if isTyping { return type(key) }
        switch stage {
        case .source: return chooseSource(key)
        case .rule: return chooseRule(key)
        case .target: return chooseTarget(key)
        }
    }

    private func matching(_ rows: [StyleTypeRow]) -> [StyleTypeRow] {
        guard !filter.isEmpty else { return rows }
        return rows.filter { filter.matches([$0.hex, $0.name(preferringRussian: true)] + $0.tags) }
    }

    private func go(to next: ReassignStage) {
        stage = next
        filter.list = ListState()
        notice.clear()
    }

    // MARK: Stages

    private func chooseSource(_ key: KeyEvent) -> Route {
        let sources = sources
        switch key {
        case .enter:
            guard let row = sources[safe: filter.list.selected] else { return .none }
            code = row.code
            go(to: .rule)
        case .esc: return filter.clear() ? .none : .pop
        case .ctrl("c"): return .quit
        default: _ = filter.take(key, count: sources.count)
        }
        return .none
    }

    private func chooseRule(_ key: KeyEvent) -> Route {
        let rules = rules
        if filter.list.navigate(key, count: rules.count) { return .none }
        switch key {
        case .enter:
            guard let rule = rules[safe: filter.list.selected] else { return .none }
            if let objection = ReassignMove(document: document, kind: kind, code: code).objection(to: rule) {
                notice.say(objection, error: true)
                return .none
            }
            chosen = rule
            if let freeCode { return move(to: freeCode) }
            go(to: .target)
        case .esc:
            if freeCode == nil { return .pop }
            go(to: .source)
        case .ctrl("c"): return .quit
        default: break
        }
        return .none
    }

    private func chooseTarget(_ key: KeyEvent) -> Route {
        let targets = targets
        switch key {
        case .tab, .backTab:
            isTyping = true
            notice.clear()
        case .enter:
            if let row = targets[safe: filter.list.selected] { return move(to: row.code) }
        case .esc:
            if !filter.clear() { go(to: .rule) }
        case .ctrl("c"): return .quit
        default: _ = filter.take(key, count: targets.count)
        }
        return .none
    }

    private func type(_ key: KeyEvent) -> Route {
        if key == .tab || key == .backTab {
            isTyping = false
            notice.clear()
            return .none
        }
        switch typed.handle(key) {
        case .typing: break
        case .cancelled:
            isTyping = false
            notice.clear()
        case .quit: return .quit
        case .accepted(let text):
            // The text stays for a correction.
            typed.text = text
            if let target = GarminTypeNumber.parse(text) { return move(to: target) }
            notice.say(t("%@ is not a type code — write it as 0x2f01", text), error: true)
        }
        return .none
    }

    private func move(to target: Int) -> Route {
        guard let chosen else { return .none }
        if let refusal = ReassignMove(document: document, kind: kind, code: code).make(chosen, to: target) {
            notice.say(refusal, error: true)
            return .none
        }
        onReassigned()
        return .pop
    }
}
