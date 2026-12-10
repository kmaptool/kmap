import Foundation

struct LocalTestMapTyp: Decodable {
    private enum CodingKeys: String, CodingKey {
        case path, familyID, codePage, polygons, lines, points, exact, all
        case inexactCodes, labels, image, line
    }

    let path: String
    let familyID: Int
    let codePage: Int
    let polygons: Int
    let lines: Int
    let points: Int
    /// Elements read exactly, and elements in all: they differ where a file holds
    /// something the reader keeps but cannot decode.
    let exact: Int
    let all: Int
    let inexactCodes: [Int]
    let labels: [LocalTestTypLabel]
    let image: LocalTestTypImage?
    let line: LocalTestTypLine?

    /// By hand: the synthesized decoder throws on a missing key even where the property has a
    /// default.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        path = try values.decode(String.self, forKey: .path)
        familyID = try values.decode(Int.self, forKey: .familyID)
        codePage = try values.decode(Int.self, forKey: .codePage)
        polygons = try values.decode(Int.self, forKey: .polygons)
        lines = try values.decode(Int.self, forKey: .lines)
        points = try values.decode(Int.self, forKey: .points)
        exact = try values.decode(Int.self, forKey: .exact)
        all = try values.decode(Int.self, forKey: .all)
        inexactCodes = try values.decodeIfPresent([Int].self, forKey: .inexactCodes) ?? []
        labels = try values.decodeIfPresent([LocalTestTypLabel].self, forKey: .labels) ?? []
        image = try values.decodeIfPresent(LocalTestTypImage.self, forKey: .image)
        line = try values.decodeIfPresent(LocalTestTypLine.self, forKey: .line)
    }
}
