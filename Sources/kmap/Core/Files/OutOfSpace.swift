import Foundation

#if os(Windows)
import WinSDK
#endif

/// The errors of a full disk.
enum OutOfSpace {
    static func isCause(of error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain, ns.code == CocoaError.fileWriteOutOfSpace.rawValue { return true }
        #if os(Windows)
        let codes = [Int(ERROR_DISK_FULL), Int(ERROR_HANDLE_DISK_FULL)]
        if let failure = error as? Win32FileFailure, codes.contains(Int(failure.code)) { return true }
        // A Windows code wrapped by Foundation, under any domain. The domain of a Swift error has a
        // dot, and its code is the number of a case.
        if ns.domain != NSCocoaErrorDomain, ns.domain != NSPOSIXErrorDomain, !ns.domain.contains("."),
            codes.contains(ns.code)
        {
            return true
        }
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(ENOSPC) { return true }
        #else
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(ENOSPC) || ns.code == Int(EDQUOT) { return true }
        #endif
        return (ns.userInfo[NSUnderlyingErrorKey] as? Error).map(isCause) ?? false
    }
}
