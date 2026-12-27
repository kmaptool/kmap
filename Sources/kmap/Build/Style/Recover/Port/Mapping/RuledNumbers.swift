/// The numbers that kmap's rules draw an object with.
struct RuledNumbers: Hashable {
    static let none = RuledNumbers(numbers: [], own: nil, isCertain: true)

    let numbers: Set<Int>
    /// That of the rule which ends the reading: the others lie over or under it.
    let own: Int?
    /// False where a condition that cannot be judged stands between them.
    let isCertain: Bool

    /// To list them in 1 order.
    var order: [Int] { numbers.sorted() + [own ?? 0, isCertain ? 1 : 0] }

    /// Where no rule ends the reading each number is the object's own.
    func isOwn(_ number: Int) -> Bool { own == nil || own == number }
}
