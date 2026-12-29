import Foundation

enum FreeName {
    /// `name`, or with the first free number from 2 where it is taken. Case-insensitive.
    static func of(_ name: String, among taken: [String]) -> String {
        let taken = Set(taken.map { $0.lowercased() })
        guard taken.contains(name.lowercased()) else { return name }
        var number = 2
        while taken.contains("\(name.lowercased()) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
}
