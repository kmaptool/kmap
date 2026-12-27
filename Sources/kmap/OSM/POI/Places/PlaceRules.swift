import Foundation

/// Which objects are points of interest with a description, and under what name.
struct PlaceRules {
    private static let interestKeys = [
        "natural", "amenity", "tourism", "historic", "shop", "leisure",
        "man_made", "waterway", "mountain_pass", "information",
        "office", "craft", "aerialway", "place"
    ]

    /// Those that are only a detail of another one.
    private static let details = [
        PlaceDetail(key: "information", of: "tourism"),
        PlaceDetail(key: "amenity", value: "drinking_water", of: "natural", "spring")
    ]

    let keys: KnownWords<PlaceKeyKind>
    private let nameKeys: [String]
    private let descriptionKeys: [String]
    private let language: String
    private let text: GPIText
    private let hidden: HiddenTags

    /// - Parameters:
    ///   - language: of the descriptions and the names of kinds.
    ///   - nameOrder: the name tags, the first one first.
    init(language: String, nameOrder: [String], codePage: Int, hidden: HiddenTags) {
        self.language = language
        self.hidden = hidden
        nameKeys = nameOrder + ReadableText.lastNameKeys
        descriptionKeys = DescriptionKeys.order(language: language)
        text = GPIText(codePage: codePage)
        keys = KnownWords(Self.interestKeys.map { ($0, .interest) } + descriptionKeys.map { ($0, .description) })
    }

    func answer(_ tags: [String: String]) -> PlaceAnswer {
        let kinds = kinds(of: tags)
        let descriptions = descriptionKeys.compactMap { tags[$0] }
        guard !kinds.isEmpty, text.readable(of: descriptions) != nil else { return .none }
        // Only objects with a description are counted as hidden.
        guard let kind = shown(of: kinds) else { return .hidden }
        let name = text.readable(of: nameKeys.compactMap { tags[$0] })
        let kindName = name == nil ? self.name(of: kind.key, value: kind.value) : nil
        let shown = RepeatedDescription.shown(
            names: (nameKeys + RepeatedDescription.nameKeys).compactMap { tags[$0] },
            kinds: [kindName].compactMap { $0 },
            ref: tags["ref"]
        )
        let telling = descriptions.filter { !RepeatedDescription.isRepeat($0, of: shown) }
        guard let description = text.readable(of: telling) else { return .uninformative }
        return .place(PlaceText(name: name ?? kindName ?? "", description: description))
    }

    /// The first kind that is neither hidden nor a detail of a hidden one.
    private func shown(of kinds: [(key: String, value: String)]) -> (key: String, value: String)? {
        let left = kinds.filter { !hidden.hides($0.key, $0.value) }
        guard left.count < kinds.count else { return left.first }
        let gone = Set(
            kinds.filter { hidden.hides($0.key, $0.value) }.flatMap {
                PlaceCompanions.tags(of: "\($0.key)=\($0.value)")
            }
        )
        return left.first { !gone.contains("\($0.key)=\($0.value)") }
    }

    /// All that an object is: a hidden peak may still be a viewpoint.
    private func kinds(of tags: [String: String]) -> [(key: String, value: String)] {
        Self.interestKeys.compactMap { key in
            guard let value = tags[key], value != "no",
                !Self.details.contains(where: { $0.tells(key, value, in: tags) })
            else {
                return nil
            }
            return (key, value)
        }
    }

    /// In the language of the map, or else in English, as the value or the key in OSM.
    private func name(of kind: String, value: String) -> String {
        text.readable(of: [language, "en"].map { KindNames.name(key: kind, value: value, language: $0) }) ?? kind
    }
}
