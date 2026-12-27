/// The rules whose objects their map was seen drawing.
struct WitnessedRules {
    private(set) var drawn: Set<String> = []
    private(set) var withOwnNumber: Set<String> = []

    static func key(_ line: DefaultRuleLine, _ kind: ElementKind) -> String {
        "\(kind.rawValue):\(line.file):\(line.text)"
    }

    mutating func insert(_ line: DefaultRuleLine, _ kind: ElementKind, isOwnNumber: Bool) {
        drawn.insert(Self.key(line, kind))
        if isOwnNumber { withOwnNumber.insert(Self.key(line, kind)) }
    }
}
