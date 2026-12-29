import Foundation

/// The image map of a coverage page: a rectangle and a link to an archive in each `<area>`.
enum ViewfinderCoverage {
    /// The size of the image, in pixels.
    private static let width = 1800, height = 900
    private static let pixelsPerDegree = 5.0

    /// Whether the page came to its end. A connection may close in the middle without an error.
    static func isWhole(_ page: Data) -> Bool {
        CodePageDecoder.latin1(page).range(of: "</html>", options: [.caseInsensitive, .backwards]) != nil
    }

    /// The names of the tiles by the URL of the archive.
    /// - Parameter address: of the page, for links relative to it.
    static func archives(on page: String, at address: URL) -> [String: [String]] {
        var archives: [String: [String]] = [:]
        // The attributes come in any order, with newlines between them.
        for tag in page.allMatches("(?is)<area[^>]*>") {
            guard let rectangle = attribute("coords", in: tag),
                let link = attribute("href", in: tag)?.trimmingCharacters(in: .whitespaces),
                let archive = ViewfinderIndex.archive(link, at: address)
            else { continue }
            archives[archive.absoluteString, default: []] += cells(in: rectangle).map(\.name).sorted()
        }
        return archives
    }

    /// The cells in a rectangle, `left,top,right,bottom` in pixels.
    static func cells(in rectangle: String) -> [DegreeCell] {
        // Cut to the image: a damaged rectangle could have millions of cells.
        let sides = rectangle.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .enumerated().map { at, pixel in min(max(pixel, 0), at % 2 == 0 ? width : height) }
        guard sides.count == 4 else { return [] }
        let degrees = sides.map { Int(Double($0) / pixelsPerDegree + 0.5) }
        let west = degrees[0] - 180, north = 90 - degrees[1], east = degrees[2] - 180, south = 90 - degrees[3]
        return (west..<max(west, east)).flatMap { lon in
            (south..<max(south, north)).map { DegreeCell(lat: $0, lon: lon) }
        }
    }

    /// In double quotes, in single ones or bare.
    private static func attribute(_ name: String, in tag: String) -> String? {
        ["\"([^\"]*)\"", "'([^']*)'", "([^\\s>]+)"].firstResult { tag.firstCapture("(?i)\(name)\\s*=\\s*\($0)") }
    }
}
