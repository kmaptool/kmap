/// `--key=value`, `--key value` for a valued key, or a bare `--flag`; the rest is positional.
struct CLIFlags {
    let positionals: [String]
    let names: Set<String>
    private let values: [String: [String]]
    private let bare: Set<String>
    private let valued: Set<String>
    private let switches: Set<String>

    /// - Parameter valued: the keys whose value may be the next argument.
    init(_ arguments: [String], valued: Set<String> = [], switches: Set<String> = []) {
        var positionals: [String] = []
        var names: Set<String> = []
        var values: [String: [String]] = [:]
        var bare: Set<String> = []
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            index += 1
            guard argument.hasPrefix("--"), argument.count > 2 else {
                positionals.append(argument)
                continue
            }
            let body = String(argument.dropFirst(2))
            if let equals = body.firstIndex(of: "=") {
                let key = String(body[..<equals])
                values[key, default: []].append(String(body[body.index(after: equals)...]))
                names.insert(key)
            } else if valued.contains(body), index < arguments.count, !arguments[index].hasPrefix("--") {
                values[body, default: []].append(arguments[index])
                names.insert(body)
                index += 1
            } else {
                names.insert(body)
                bare.insert(body)
            }
        }
        self.positionals = positionals
        self.names = names
        self.values = values
        self.bare = bare
        self.valued = valued
        self.switches = switches
    }

    func has(_ name: String) -> Bool { names.contains(name) }

    func value(_ name: String) -> String? { values[name]?.last }

    func values(_ name: String) -> [String] { values[name] ?? [] }

    func isBare(_ name: String) -> Bool { bare.contains(name) }

    func int(_ name: String) -> Int? { value(name).flatMap { Int($0) } }

    /// `Double` also parses `inf` and `nan`.
    func double(_ name: String) -> Double? { value(name).flatMap { Double($0) }.flatMap { $0.isFinite ? $0 : nil } }

    func notNumbers(_ names: [String]) -> [String] {
        names.filter { has($0) && double($0) == nil }
    }

    func notWholeNumbers(_ names: [String]) -> [String] {
        names.filter { has($0) && int($0) == nil }
    }

    func refusal(_ command: String, positionals most: Int? = nil) -> Int32? {
        if let unknown = names.subtracting(valued).subtracting(switches).sorted().first {
            return CLIOutput.refuse("unknown option for kmap \(command): --\(unknown)")
        }
        if let bare = valued.filter({ isBare($0) || values($0).contains("") }).sorted().first {
            return CLIOutput.refuse("missing value for --\(bare): --\(bare)=<value>")
        }
        if let given = switches.filter({ value($0) != nil }).sorted().first {
            return CLIOutput.refuse("unexpected value for --\(given)")
        }
        if let most, positionals.count > most {
            return CLIOutput.refuse("unexpected argument for kmap \(command): \(positionals[most])")
        }
        return nil
    }
}
