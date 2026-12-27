/// The tags with the description of an object.
enum DescriptionKeys {
    private static let any = "description"
    private static let english = any + ":en"

    /// In the order for readers of a language, "ru" or "en" among others.
    static func order(language: String) -> [String] {
        let own = any + ":" + language
        return own == english ? [own, any] : [own, any, english]
    }
}
