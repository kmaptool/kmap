/// How the objects of 1 kind are read, found once for each set of tags.
struct NumberMemo {
    private let numbers: ObjectNumbers
    private let kind: MapElementKind
    private let deciding: ToldTags
    private var told: [[String: String]: ObjectReading] = [:]

    init(_ numbers: ObjectNumbers, _ kind: MapElementKind) {
        self.numbers = numbers
        self.kind = kind
        deciding = numbers.told(kind).separate
    }

    mutating func of(_ tags: [String: String], area: Double?) -> ObjectReading {
        let alike = deciding.of(tags)
        if let known = told[alike] { return known }
        let reading = numbers.read(kind, alike, area: area)
        if !reading.isByArea { told[alike] = reading }
        return reading
    }
}
