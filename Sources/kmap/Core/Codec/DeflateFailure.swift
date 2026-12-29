import Foundation

enum DeflateFailure: LocalizedError, Equatable {
    /// The result code of libdeflate.
    case corrupt(Int32)
    /// The stream has another size than declared.
    case unexpectedSize(expected: Int, got: Int)

    var errorDescription: String? {
        switch self {
        case .corrupt(let code): return "a compressed stream would not inflate (\(code))"
        case .unexpectedSize(let expected, let got): return "a stream claiming \(expected) bytes inflated to \(got)"
        }
    }
}
