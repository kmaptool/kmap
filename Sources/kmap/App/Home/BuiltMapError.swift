import Foundation

enum BuiltMapError: LocalizedError {
    case beingWritten(URL)
    case noLocks
    case notDeleted(Error)

    var errorDescription: String? {
        switch self {
        case .beingWritten(let folder):
            t("another build is writing into %@ — wait for it to end, or stop it", PathText.display(folder))
        case .noLocks:
            t(
                "kmap cannot open its lock files in %@, so it cannot tell whether a build writes there",
                PathText.display(Paths.locks)
            )
        case .notDeleted(let error): t("could not delete: %@", error.localizedDescription)
        }
    }
}
