import Foundation

struct JavaSearch {
    /// Empty where none is set.
    let configured: String
    private let environment: [String: String]

    init(settings: Settings, environment: [String: String] = ProcessInfo.processInfo.environment) {
        let typed = settings.javaBinary
        let isSet = !typed.trimmingCharacters(in: .whitespaces).isEmpty
        configured = isSet ? PathText.expand(typed).nativePath : ""
        self.environment = environment
    }

    var named: [String] { JavaLocations.named(configured: configured, environment: environment) }

    /// A configured Java is never replaced by a newer one.
    static func preferred(found: JavaRuntime, own: JavaRuntime?) -> JavaRuntime {
        guard let own, let ownMajor = own.major, ownMajor > (found.major ?? 0) else { return found }
        return own
    }

    func first(compilerNeeded: Bool = false) -> JavaRuntime? {
        let candidates = JavaLocations.all(configured: configured, environment: environment)
        guard
            let found = candidates.firstResult({ JavaProbe.runtime(at: $0, compilerNeeded: compilerNeeded) })
        else { return nil }
        guard !named.contains(found.path), let own = OwnJava.installed()?.path, own != found.path else { return found }
        return Self.preferred(found: found, own: JavaProbe.runtime(at: own, compilerNeeded: compilerNeeded))
    }
}
