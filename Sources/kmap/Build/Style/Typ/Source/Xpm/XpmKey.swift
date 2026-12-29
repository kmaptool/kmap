/// The keys of a palette, in a fixed order, so that a picture always gives the same text.
enum XpmKey {
    /// Every character but the quote, which ends the string.
    static let alphabet = Array(
        "!#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[]^_"
            + "abcdefghijklmnopqrstuvwxyz{|}~"
    )

    /// The index in the digits of the alphabet, the most significant first.
    static func key(_ index: Int, width: Int) -> String {
        let n = alphabet.count
        var digits: [Character] = []
        var rest = index
        for _ in 0..<max(1, width) {
            digits.append(alphabet[rest % n])
            rest /= n
        }
        return String(digits.reversed())
    }

    /// 1 character while the alphabet lasts, else 2.
    static func width(forColours count: Int) -> Int { count <= alphabet.count ? 1 : 2 }
}
