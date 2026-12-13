extension String {
    /// `padding(toLength:)` counts UTF-16 and cuts an emoji in half.
    func padded(to width: Int) -> String {
        self + String(repeating: " ", count: max(0, width - count))
    }
}
