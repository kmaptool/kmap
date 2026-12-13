/// Passes an event where a bar moved by a percent or the detail changed.
struct ProgressGate {
    static let visibleStep = 0.01

    private var lastOverall = -1.0
    private var lastFraction: [String: Double] = [:]
    private var lastDetail: [String: String] = [:]

    mutating func speaks(stage id: String, fraction: Double?, overall: Double, detail: String) -> Bool {
        let moved = abs((fraction ?? 0) - (lastFraction[id] ?? -1)) >= Self.visibleStep
        let grew = abs(overall - lastOverall) >= Self.visibleStep
        let said = detail != lastDetail[id]
        guard moved || grew || said else { return false }
        lastFraction[id] = fraction ?? 0
        lastDetail[id] = detail
        lastOverall = overall
        return true
    }
}
