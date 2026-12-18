extension Sequence {
    /// `lazy.compactMap(_:).first` calls `transform` 2 times for the element it returns, and traps
    /// where the 2nd answer is nil.
    func firstResult<Result>(_ transform: (Element) throws -> Result?) rethrows -> Result? {
        for element in self {
            if let result = try transform(element) { return result }
        }
        return nil
    }
}
