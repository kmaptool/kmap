import Foundation

enum DeriveKeys {
    static func code(_ kind: ElementKind, _ type: Int) -> String {
        "\(kind.rawValue):\(String(type, radix: 16))"
    }

    /// A bucket's key within its class: buildings and open ground compete apart.
    static func classed(_ bucket: String, _ meaning: MeaningBucket) -> String {
        bucket + (meaning.isBuilt ? "#built" : "#open")
    }

    static func key(of tag: String) -> String {
        String(tag.split(separator: "=").first ?? "")
    }
}
