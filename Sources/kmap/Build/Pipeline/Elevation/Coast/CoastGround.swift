/// What a tile of the coastline data has.
enum CoastGround: Equatable {
    case sea
    case land
    /// Both, in this file.
    case shore(String)

    /// From a line of the index.
    init(_ word: String) {
        switch word {
        case "sea": self = .sea
        case "land": self = .land
        default: self = .shore(word)
        }
    }
}
