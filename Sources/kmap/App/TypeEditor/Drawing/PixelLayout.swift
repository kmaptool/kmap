import Foundation

/// The positions of the picture and the palette, as last drawn. Both scroll. A pixel is 2 cells
/// wide.
struct PixelLayout {
    static let paletteWidth = 22
    private static let rulerWidth = 3
    private static let gap = 3

    private(set) var canvas = (x: 0, y: 0)
    /// The first visible pixel.
    private(set) var first = (x: 0, y: 0)
    /// In pixels.
    private(set) var window = (across: 0, down: 0)
    private(set) var palette = (x: 0, y: 0)
    private(set) var firstColour = 0
    private(set) var shownColours = 0
    /// The row under the picture, for the pixel at the cursor. The prompt is on the next one.
    private(set) var readoutY = 0

    var columns: Range<Int> { first.x..<(first.x + window.across) }
    var rows: Range<Int> { first.y..<(first.y + window.down) }

    /// The windows follow the cursor and the selected colour.
    mutating func fit(_ picture: XpmBlock, in rect: Rect, cursor: (x: Int, y: Int), selected: Int) {
        canvas = (rect.x + Self.rulerWidth, rect.y + 2)
        let room = (rect.maxX - canvas.x - Self.paletteWidth - Self.gap) / 2
        window.across = max(1, min(picture.width, room))
        window.down = max(1, min(picture.height, rect.maxY - 2 - canvas.y))
        first.x = Self.follow(cursor.x, from: first.x, showing: window.across, of: picture.width)
        first.y = Self.follow(cursor.y, from: first.y, showing: window.down, of: picture.height)

        readoutY = min(canvas.y + window.down + 1, rect.maxY - 2)
        palette = (canvas.x + window.across * 2 + Self.gap, canvas.y)
        let colours = picture.palette.count
        shownColours = max(0, min(colours, readoutY - canvas.y))
        firstColour = Self.follow(selected, from: firstColour, showing: max(1, shownColours), of: colours)
    }

    /// Nil outside the window.
    func pixel(at event: MouseEvent, in picture: XpmBlock) -> (x: Int, y: Int)? {
        guard event.x >= canvas.x, event.y >= canvas.y else { return nil }
        let (column, row) = ((event.x - canvas.x) / 2, event.y - canvas.y)
        guard column < window.across, row < window.down else { return nil }
        let (x, y) = (column + first.x, row + first.y)
        return x < picture.width && y < picture.height ? (x, y) : nil
    }

    func colour(at event: MouseEvent, in picture: XpmBlock) -> Int? {
        let row = event.y - palette.y
        guard (0..<shownColours).contains(row), event.x >= palette.x else { return nil }
        let index = row + firstColour
        return index < picture.palette.count ? index : nil
    }

    private static func follow(_ cursor: Int, from first: Int, showing shown: Int, of total: Int) -> Int {
        let nearest = min(cursor, max(first, cursor - shown + 1))
        return max(0, min(nearest, total - shown))
    }
}
