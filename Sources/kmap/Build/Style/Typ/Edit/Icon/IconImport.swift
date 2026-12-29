import Foundation

/// Turns a picture file into a TYP drawing.
enum IconImport {
    /// Garmin icons are 255 x 255 at most.
    private static let largestSize = 255

    /// - Parameter size: of the square grid. Another picture is stretched, not cropped.
    static func load(_ url: URL, size: Int) throws -> ImportedIcon {
        guard FileTools.exists(url) else { throw IconImportError.notFound(PathText.display(url)) }
        guard size > 0, size <= largestSize else { throw IconImportError.empty }
        guard let picture = PictureFile.read(url, wanted: size) else {
            throw IconImportError.unreadable(url.lastPathComponent)
        }
        let grid = Resampling.resampled(picture.bitmap, toSquare: size)
        guard !grid.isEmpty else { throw IconImportError.empty }
        return IconQuantiser(grid, size: size).icon(ofFile: picture.nominal)
    }
}
