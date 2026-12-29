#if os(Windows)
import Foundation
import WinSDK

/// A failed call of the Win32 API on a file.
struct Win32FileFailure: Error, CustomStringConvertible, LocalizedError {
    let operation: String
    let path: String
    let code: DWORD

    /// With the last error of the system, so it must be made right after the failed call.
    init(_ operation: String, _ path: String) {
        self.init(operation, path, code: GetLastError())
    }

    init(_ operation: String, _ path: String, code: DWORD) {
        self.operation = operation
        self.path = path
        self.code = code
    }

    var description: String { "\(operation) \(path): Windows error \(code)" }
    var errorDescription: String? { description }

    /// Whether another process may have the file for a moment: unshared, undeletable, locked in
    /// part or mapped.
    static func isTransient(_ error: Error) -> Bool {
        (error as? Win32FileFailure).map { isTransient($0.code) } ?? false
    }

    /// The same for an error of Foundation, which has the code of the system in the underlying
    /// error.
    static func isTransientInFoundation(_ error: Error) -> Bool {
        if isTransient(error) { return true }
        let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError
        if let code = underlying?.code, isTransient(DWORD(clamping: code)) { return true }
        let cocoa = (error as NSError).code
        return cocoa == CocoaError.fileWriteNoPermission.rawValue || cocoa == CocoaError.fileLocking.rawValue
    }

    private static func isTransient(_ code: DWORD) -> Bool {
        code == DWORD(ERROR_SHARING_VIOLATION) || code == DWORD(ERROR_ACCESS_DENIED)
            || code == DWORD(ERROR_LOCK_VIOLATION) || code == DWORD(ERROR_USER_MAPPED_FILE)
    }
}
#endif
