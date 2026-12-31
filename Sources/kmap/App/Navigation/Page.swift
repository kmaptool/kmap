import Foundation

struct Page {
    var name: String
    /// The current object of the screen, for the title.
    var subject: String?
    var keys: [Hint]

    init(_ name: String, subject: String? = nil, keys: [Hint] = []) {
        self.name = name
        self.subject = subject
        self.keys = keys
    }

    var title: String {
        guard let subject, !subject.isEmpty else { return name }
        return "\(name) · \(subject)"
    }
}
