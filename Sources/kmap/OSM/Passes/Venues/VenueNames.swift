/// The names of a venue by the language, empty where there is none. A map shows 1 of them.
struct VenueNames: Equatable {
    var own = ""
    var russian = ""
    var english = ""

    var all: [String] { [own, russian, english].filter { !$0.isEmpty } }
    var isEmpty: Bool { own.isEmpty && russian.isEmpty && english.isEmpty }

    func has(_ name: String) -> Bool { name == own || name == russian || name == english }

    /// Whether these show each of the others. For a language without a name any other one stands,
    /// and for `name` none, as a map may show that alone.
    func covers(_ others: VenueNames) -> Bool {
        [own, ""].contains(others.own) && shows(others.russian, by: russian) && shows(others.english, by: english)
    }

    private func shows(_ name: String, by same: String) -> Bool {
        name == same || name.isEmpty || (same.isEmpty && has(name))
    }
}
