/// What the rules of a kind can tell of an object's tags: which they ask for, and of which the
/// value.
struct ToldTags {
    /// By key: whether the value counts, or only that the tag is there.
    private var keys: [String: Bool] = [:]

    init(of statements: [(statement: StyleStatement, condition: RuleExpression)]) {
        for (statement, condition) in statements {
            for (key, isCompared) in condition.keys { keys[key] = (keys[key] ?? false) || isCompared }
            for key in statement.actions.flatMap(\.sources) where keys[key] == nil { keys[key] = false }
        }
        // A value counts too where it goes into a tag whose value does.
        let actions = statements.flatMap(\.statement.actions)
        var isDone = false
        while !isDone {
            isDone = true
            for action in actions {
                guard let made = action.made, keys[made] == true else { continue }
                for key in action.sources where keys[key] != true {
                    keys[key] = true
                    isDone = false
                }
            }
        }
    }

    /// With storage of its own: threads that share 1 wait for each other to count its users.
    var separate: ToldTags {
        var copy = self
        copy.keys.reserveCapacity(keys.capacity + 1)
        return copy
    }

    /// Objects alike in these have the same numbers.
    func of(_ tags: [String: String]) -> [String: String] {
        var told = [String: String](minimumCapacity: tags.count)
        for (key, value) in tags {
            if let counts = keys[key] { told[key] = counts ? value : "" }
        }
        return told
    }
}
