#if os(Windows)
import Foundation
import WinSDK

/// A Win32 call on a file refused, with the error code of the system.
struct Win32FileFailure: Error, CustomStringConvertible, LocalizedError {
    let operation: String
    let path: String
    let code: DWORD

    var description: String { "\(operation) \(path): Windows error \(code)" }
    var errorDescription: String? { description }
}
#endif
