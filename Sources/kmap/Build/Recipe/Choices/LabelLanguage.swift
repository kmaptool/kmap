/// The language of the labels on the map. The names are keys of translations, as a static text
/// would stay in the language it was first read in.
struct LabelLanguage: Equatable {
    static let local = LabelLanguage(
        id: "local",
        nameKey: "Local",
        tagList: ""
    )

    /// `name` before `int_name`, which is in Latin letters: a place in Russia without `name:ru` has
    /// a Cyrillic `name`.
    static let russian = LabelLanguage(
        id: "ru",
        nameKey: "Russian",
        tagList: "name:ru,name,int_name"
    )

    static let english = LabelLanguage(
        id: "en",
        nameKey: "English",
        tagList: "name:en,int_name,name"
    )

    static let all = [local, russian, english]

    /// Local for an unknown list of tags.
    static func of(tagList: String) -> LabelLanguage { all.first { $0.tagList == tagList } ?? .local }

    let id: String
    let nameKey: String
    /// For `--name-tag-list` of mkgmap. Empty where it is not passed.
    let tagList: String

    var name: String { t(nameKey) }
}
