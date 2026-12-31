import Foundation

/// A subject deleted on `y`. The screen shows the question in its last row.
struct DeletionQuestion<Subject> {
    let subject: Subject

    var hints: [Hint] { [Hint(key: "y", label: t("delete")), Hint(key: "n", label: t("keep it"))] }
}

extension Optional {
    /// `y` and `n` close the question. ^C keeps it, as the program may ask before it quits. Nil
    /// without a question.
    mutating func take<S>(_ key: KeyEvent) -> (answer: YesNo.Answer?, subject: S)?
    where Wrapped == DeletionQuestion<S> {
        guard let open = self else { return nil }
        let answer = YesNo.answer(key)
        if answer == .yes || answer == .no { self = nil }
        return (answer, open.subject)
    }
}
