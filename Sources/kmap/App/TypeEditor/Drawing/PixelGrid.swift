import Foundation

/// The palette indices of the pixels of a picture, row by row.
struct PixelGrid: Equatable {
    var rows: [[Int]]

    /// A pixel missing in a damaged file, or with an unknown key, has the first colour.
    init(_ picture: XpmBlock) {
        var indices: [String: Int] = [:]
        for (index, entry) in picture.palette.enumerated() { indices[entry.key] = index }
        let width = max(1, picture.charsPerPixel)

        rows = []
        for row in picture.rows.prefix(picture.height) {
            var line: [Int] = []
            var at = row.startIndex
            while at < row.endIndex, line.count < picture.width {
                let next = row.index(at, offsetBy: width, limitedBy: row.endIndex) ?? row.endIndex
                line.append(indices[String(row[at..<next])] ?? 0)
                at = next
            }
            line += Array(repeating: 0, count: picture.width - line.count)
            rows.append(line)
        }
        while rows.count < picture.height { rows.append(Array(repeating: 0, count: picture.width)) }
    }

    /// These pixels with the size, the palette and the key width of `picture`.
    func picture(like picture: XpmBlock) -> XpmBlock {
        let palette = picture.palette
        return XpmBlock(
            width: picture.width,
            height: picture.height,
            declaredColours: palette.count,
            charsPerPixel: picture.charsPerPixel,
            palette: palette,
            rows: rows.map { line in line.map { palette[min($0, palette.count - 1)].key }.joined() }
        )
    }
}
