/// What the compiler of mkgmap accepts in the palette of a line or polygon.
enum TypColourRules {
    /// Up to 4 colours, at most 1 clear in each of the day and night pairs, never as the only
    /// colour. In the order of the compiler.
    /// - Parameter colours: nil for clear.
    static func refusal(of colours: [String?]) -> TypEditError? {
        guard colours.count <= 4 else { return .tooManyColours }
        let pairs = [0, 2].filter { $0 < colours.count }.map { colours[$0..<min($0 + 2, colours.count)] }
        if pairs.contains(where: { $0.count == 1 && $0.first == .some(nil) }) { return .onlyColourClear }
        if let clear = pairs.firstIndex(where: { $0.allSatisfy { $0 == nil } }) { return .bothClear(night: clear == 1) }
        return nil
    }
}
