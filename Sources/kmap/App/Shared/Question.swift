import Foundation

/// A modal dialog with its subject, as the row to delete or the file to import. Both are dropped
/// together.
struct Question<Subject> {
    var dialog: Dialog
    let subject: Subject

    var footerHints: [Hint] { dialog.footerHints }

    func render(into s: Surface, rect: Rect, theme: Theme) {
        dialog.render(into: s, rect: rect, theme: theme)
    }
}

extension Optional {
    /// Passes a key to the open question. An answer closes it and is returned with the subject. Nil
    /// without a question.
    mutating func take<S>(_ key: KeyEvent) -> (answer: Dialog.Outcome, subject: S)?
    where Wrapped == Question<S> {
        guard var open = self else { return nil }
        let answer = open.dialog.handle(key)
        self = answer == .none ? open : nil
        return (answer, open.subject)
    }
}
