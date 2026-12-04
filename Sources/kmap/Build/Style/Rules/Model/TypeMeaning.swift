import Foundation

/// What 1 type code stands for, as the rules that emit it say.
struct TypeMeaning: Equatable {
    let kind: MapElementKind
    let code: Int

    let rules: [TypeRule]

    /// In the order first seen. Several are usual.
    let tags: [String]

    var conditions: [String] { rules.map(\.condition) }

    /// Lowercase, of 2 digits below 0x100 and 4 above.
    static func hex(_ code: Int) -> String {
        String(format: code > 0xFF ? "0x%04x" : "0x%02x", code)
    }
}
