import Foundation

/// Logs what each step took, where timing is asked for.
struct StepClock {
    private let log: (String) -> Void
    private let indent: String
    private let atLeast: Double
    private var mark = Date()

    init(indent: String = "", atLeast: Double = 0.2, log: @escaping (String) -> Void) {
        self.indent = indent
        self.atLeast = atLeast
        self.log = log
    }

    mutating func took(_ what: String) {
        if let line = Measured.line(indent + what, since: mark, atLeast: atLeast) { log(line) }
        mark = Date()
    }
}
