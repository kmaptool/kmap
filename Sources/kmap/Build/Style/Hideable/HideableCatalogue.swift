import Foundation

/// Written from the finished rules before any choice is applied, as hides are substituted into
/// those. The copy in the binary serves until a style is made.
enum HideableCatalogue {
    private static let held = Locked<String?>(nil)

    /// Beside the rules it was read from, so both are made and discarded together.
    static var url: URL {
        StyleFolders.base.appendingPathComponent("hideable.txt")
    }

    /// Beside the points file, as the base style is made in a staging folder and swapped in.
    static func destination(besidePoints points: URL) -> URL {
        points.deletingLastPathComponent().appendingPathComponent("hideable.txt")
    }

    /// A failed write leaves the previous one.
    /// - Returns: the number of features.
    @discardableResult
    static func record(pointsAt points: URL) -> Int {
        guard let text = try? String(contentsOf: points, encoding: .utf8) else { return 0 }
        let made = HideableGenerator.catalogue(fromPoints: text)
        let beside = destination(besidePoints: points)
        guard (try? FileTools.write(made.text, to: beside)) != nil else {
            return 0
        }
        held.withLock { $0 = made.text }
        HideableFeatures.forget()
        return made.features
    }

    static func text() -> String {
        if let text = held.withLock({ $0 }) { return text }
        let found =
            (try? String(contentsOf: url, encoding: .utf8))
            ?? StyleAssets.hideableCatalogue
        held.withLock { $0 = found }
        return found
    }
}
