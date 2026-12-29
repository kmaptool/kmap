/// Which of the 2 drawings of a TYP a build keeps. The raw values are saved in profiles.
enum TypTheme: String, CaseIterable {
    /// The file as it is.
    case all
    case day
    /// The night drawing in place of the day one, shown at any hour.
    case night
}
