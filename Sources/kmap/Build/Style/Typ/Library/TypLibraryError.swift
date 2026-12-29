import Foundation

enum TypLibraryError: LocalizedError {
    case notFound(String)
    case notATyp(String)
    case noTypInside(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let path): return t("%@: no such file", path)
        case .notATyp(let name): return t("%@ is neither a TYP nor a Garmin .img", name)
        case .noTypInside(let name): return t("%@ holds no TYP", name)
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
