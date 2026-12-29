import Foundation

enum IconImportError: LocalizedError {
    case notFound(String)
    case unreadable(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .notFound(let path): return t("%@: no such file", path)
        case .unreadable(let name):
            return t(
                "%@ could not be read as a picture. PNG, JPEG, TIFF, GIF and BMP "
                    + "work; SVG works where the system can draw it.",
                name
            )
        case .empty: return t("that picture has no pixels in it")
        }
    }
}
