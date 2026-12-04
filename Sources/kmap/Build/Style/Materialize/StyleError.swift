import Foundation

enum StyleError: Error, LocalizedError {
    case noMkgmap
    case extractionFailed(String)
    case usersOwnFolder(String)
    case sheetUnreadable(String)
    case incomplete(missing: [String])

    var errorDescription: String? {
        switch self {
        case .noMkgmap: return t("mkgmap.jar is needed to unpack the base style")
        case .extractionFailed(let why): return t("could not unpack the base style: %@", why)
        case .usersOwnFolder(let path):
            return t("%@ is a folder of your own, which kmap does not replace: rename it", path)
        case .sheetUnreadable(let path): return t("the reassignment sheet %@ cannot be read", path)
        case .incomplete(let files):
            return t("the rules were not finished: %@ missing", files.joined(separator: ", "))
        }
    }
}
