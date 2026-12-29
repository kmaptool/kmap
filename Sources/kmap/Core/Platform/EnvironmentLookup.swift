import Foundation

extension Dictionary where Key == String, Value == String {
    /// In any case of letters on Windows.
    func variable(_ name: String, on platform: Platform = Platform.current) -> String? {
        if let exact = self[name] { return exact }
        guard platform.usesWindowsPaths else { return nil }
        let wanted = name.lowercased()
        return first { $0.key.lowercased() == wanted }?.value
    }
}
