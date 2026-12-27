/// Statements by the tags 1 of which each needs, so an object meets only its own.
struct StatementIndex {
    private var byKey: [String: [Int]] = [:]
    private var byTag: [String: [String: [Int]]] = [:]
    private var ofAny: [Int] = []

    mutating func add(_ at: Int, asking asked: [(key: String, value: String?)]?) {
        guard let asked else {
            ofAny.append(at)
            return
        }
        for (key, value) in asked {
            if let value {
                byTag[key, default: [:]][value, default: []].append(at)
            } else {
                byKey[key, default: []].append(at)
            }
        }
    }

    /// In order, each once.
    func met(by tags: [String: String]) -> [Int] {
        var met = ofAny
        for (key, value) in tags { add(key, value, to: &met) }
        return Self.ordered(met)
    }

    /// With those that a changed tag brings in.
    func met(_ waiting: ArraySlice<Int>, after at: Int, by key: String, _ value: String) -> [Int] {
        var met = Array(waiting)
        add(key, value, to: &met)
        return Self.ordered(met.filter { $0 > at })
    }

    private func add(_ key: String, _ value: String, to met: inout [Int]) {
        if let more = byKey[key] { met += more }
        if let more = byTag[key]?[value] { met += more }
    }

    private static func ordered(_ met: [Int]) -> [Int] {
        var out: [Int] = []
        for at in met.sorted() where out.last != at { out.append(at) }
        return out
    }
}
