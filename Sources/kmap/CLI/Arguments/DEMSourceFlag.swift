enum DEMSourceFlag {
    static func refusal(of csv: String) -> String? {
        let list = DEMSourceList(csv), unknown = list.unknown
        guard unknown.isEmpty else { return "--sources: source not found: \(unknown.joined(separator: ", "))" }
        return list.ids.isEmpty ? "--sources: the list is empty" : nil
    }
}
