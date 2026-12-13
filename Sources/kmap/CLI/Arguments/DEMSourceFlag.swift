enum DEMSourceFlag {
    static func refusal(of csv: String) -> String? {
        let unknown = DEMSources.unknownIDs(in: csv)
        guard unknown.isEmpty else { return "--sources: source not found: \(unknown.joined(separator: ", "))" }
        return CopernicusDEM.canonicalSourceList(csv).isEmpty ? "--sources: the list is empty" : nil
    }
}
