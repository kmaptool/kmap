/// New lines for a range of the source as read.
struct TypLineEdit {
    let range: Range<Int>
    let replacement: [String]

    static func removal(_ range: Range<Int>) -> TypLineEdit { TypLineEdit(range: range, replacement: []) }
}
