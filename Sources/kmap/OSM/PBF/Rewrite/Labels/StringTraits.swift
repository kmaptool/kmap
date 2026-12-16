import Foundation

/// What the label rules may change in an object with this string.
struct StringTraits: OptionSet {
    static let descriptionKey = StringTraits(rawValue: 1)
    static let unprintable = StringTraits(rawValue: 2)
    static let unreadable = StringTraits(rawValue: 4)

    let rawValue: UInt8
}
