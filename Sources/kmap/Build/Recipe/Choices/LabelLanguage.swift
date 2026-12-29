/// The language of the labels on the map. The names are keys of translations, as a static text
/// would stay in the language it was first read in.
struct LabelLanguage: Equatable {
    static let local = LabelLanguage(
        id: "local",
        nameKey: "Local",
        tagList: "",
        noteKey: "whatever the local mappers wrote — Russian in Russia, German in Germany"
    )

    /// `name` before `int_name`, which is in Latin letters: a place in Russia without `name:ru` has
    /// a Cyrillic `name`.
    static let russian = LabelLanguage(
        id: "ru",
        nameKey: "Russian",
        tagList: "name:ru,name,int_name",
        noteKey: "prefer the Russian name where OSM has one"
    )

    static let english = LabelLanguage(
        id: "en",
        nameKey: "English",
        tagList: "name:en,int_name,name",
        noteKey: "prefer the English name where OSM has one"
    )

    static let all = [local, russian, english]

    let id: String
    let nameKey: String
    /// For `--name-tag-list` of mkgmap. Empty where it is not passed.
    let tagList: String
    let noteKey: String

    var name: String { t(nameKey) }
    var note: String { t(noteKey) }
}
