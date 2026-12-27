/// A tag that is only a detail of another tag of the same object.
struct PlaceDetail {
    let key: String
    /// Nil for any, as `mainValue`.
    let value: String?
    let mainKey: String
    let mainValue: String?

    init(key: String, value: String? = nil, of mainKey: String, _ mainValue: String? = nil) {
        self.key = key
        self.value = value
        self.mainKey = mainKey
        self.mainValue = mainValue
    }

    func tells(_ key: String, _ value: String, in tags: [String: String]) -> Bool {
        guard key == self.key, self.value == nil || self.value == value, let main = tags[mainKey], main != "no"
        else { return false }
        return mainValue == nil || mainValue == main
    }
}
