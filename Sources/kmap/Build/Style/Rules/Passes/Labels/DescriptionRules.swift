/// A rule for each tag that may hold the description, where no tag before it does.
enum DescriptionRules {
    static func text(when condition: String = "", cyrillic: Bool, action: (String) -> String) -> String {
        let order = DescriptionKeys.order(language: cyrillic ? "ru" : "en")
        return order.enumerated().map { at, tag in
            condition + tag + "=*" + order[..<at].map { " & \($0)!=*" }.joined() + " { " + action(tag) + " }"
        }.joined(separator: "\n")
    }
}
