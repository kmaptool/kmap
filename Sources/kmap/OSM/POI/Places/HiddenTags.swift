import Foundation

/// The kinds of objects left out, as hidden on the map.
struct HiddenTags {
    private var values: [String: Set<String>] = [:]
    /// Hidden whatever the value.
    private var keys: Set<String> = []

    /// - Parameter list: `key=value` or `key=*`, or several with commas.
    init(_ list: [String] = []) {
        for item in list.flatMap({ $0.split(separator: ",") }) {
            guard let equals = item.firstIndex(of: "=") else { continue }
            let key = item[..<equals].trimmingCharacters(in: .whitespaces)
            let value = item[item.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            if value == "*" { keys.insert(key) } else { values[key, default: []].insert(value) }
        }
    }

    func hides(_ key: String, _ value: String) -> Bool {
        keys.contains(key) || values[key]?.contains(value) ?? false
    }
}
