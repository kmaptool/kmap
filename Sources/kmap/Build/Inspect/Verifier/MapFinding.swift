struct MapFinding {
    let level: MapFindingLevel
    let label: String
    let detail: String

    init(_ level: MapFindingLevel, _ label: String, _ detail: String) {
        self.level = level
        self.label = label
        self.detail = detail
    }
}
