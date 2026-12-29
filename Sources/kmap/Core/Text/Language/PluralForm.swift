/// The plural categories of CLDR, for the languages of the interface.
enum PluralForm {
    static func name(for count: Int, in language: Lang) -> String {
        let n = abs(count)
        switch language {
        case .en:
            return n == 1 ? "one" : "other"
        case .ru:
            let mod10 = n % 10
            let mod100 = n % 100
            if mod10 == 1 && mod100 != 11 { return "one" }
            if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "few" }
            return "many"
        }
    }
}
