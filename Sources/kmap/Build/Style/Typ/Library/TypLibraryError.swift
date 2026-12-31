import Foundation

enum TypLibraryError: LocalizedError {
    case notFound(String)
    case notATyp(String)
    case noTypInside(String)
    case outside(String)
    case readOnly
    case noName
    case changed(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let path): return t("%@: no such file", path)
        case .notATyp(let name): return t("%@ is neither a TYP nor a Garmin .img", name)
        case .noTypInside(let name): return t("%@ holds no TYP", name)
        case .outside(let path): return t("%@ is outside the TYP library and cannot be edited", path)
        case .readOnly: return t("this style is read-only — take an editable copy first")
        case .noName: return t("no style name is given")
        case .changed(let name):
            return t("%@ was changed by another program — the edit was not saved", name)
        case .failed(let why): return why
        }
    }

    /// Any error of `body` as `failed`.
    static func wrapping<T>(_ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch {
            throw TypLibraryError.failed(error.localizedDescription)
        }
    }
}
