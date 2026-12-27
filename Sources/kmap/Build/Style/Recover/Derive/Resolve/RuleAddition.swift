import Foundation

struct RuleAddition {
    let tag: String
    let key: String
    let type: Int
    let witnesses: Int
    /// The same elements for 1 tag are 2 layers; different ones are 2 kinds.
    let ids: Set<Int64>
    var resolutions: [Int: Int] = [:]
    /// Written with `& building!=*`: their map draws the buildings with this tag as buildings.
    var openOnly = false

    /// Of its key.
    func takes(_ value: String) -> Bool { tag.dropFirst(key.count + 1) == value || tag == key + "=*" }
}
