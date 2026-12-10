import Foundation

/// The evidence's keys for codes, `L11f14` and the like.
enum PortKeys {
    static func key(_ kind: MapElementKind, _ code: Int) -> String {
        switch kind {
        case .line: return "L" + String(code, radix: 16)
        case .polygon: return "A" + String(code, radix: 16)
        case .point: return "P" + String(code, radix: 16)
        }
    }

    static func read(_ key: String) -> (MapElementKind, Int)? {
        guard let first = key.first, let code = Int(key.dropFirst(), radix: 16)
        else { return nil }
        switch first {
        case "L": return (.line, code)
        case "A": return (.polygon, code)
        case "P": return (.point, code)
        default: return nil
        }
    }
}
