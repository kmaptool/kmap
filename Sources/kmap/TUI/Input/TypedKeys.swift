extension String {
    /// Adds or removes characters at the end. A line break is dropped, as a copied line ends in
    /// one.
    /// - Returns: false for a key that types nothing.
    mutating func type(_ key: KeyEvent) -> Bool {
        switch key {
        case .char(let typed): append(typed)
        case .paste(let pasted): self += pasted.filter { !$0.isNewline }
        case .backspace: if !isEmpty { removeLast() }
        default: return false
        }
        return true
    }
}
