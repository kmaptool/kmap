import Foundation

enum RecoverLibraryEntry: Equatable {
    case style(URL)
    /// An exit code: no style, and the reason is printed.
    case ended(Int32)

    var style: URL? { if case .style(let url) = self { url } else { nil } }

    var code: Int32? { if case .ended(let code) = self { code } else { nil } }
}
