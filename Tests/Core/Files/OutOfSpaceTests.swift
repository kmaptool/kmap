import XCTest

@testable import kmap

final class OutOfSpaceTests: XCTestCase {
    /// Plain, from Foundation, or wrapped.
    func testAFullDiskIsKnownHoweverItIsWrapped() {
        XCTAssertTrue(OutOfSpace.isCause(of: POSIXError(.ENOSPC)))
        XCTAssertTrue(OutOfSpace.isCause(of: CocoaError(.fileWriteOutOfSpace)))
        #if !os(Windows)
        XCTAssertTrue(OutOfSpace.isCause(of: POSIXError(.EDQUOT)), "a quota")
        #endif
        let wrapped = NSError(
            domain: NSCocoaErrorDomain,
            code: CocoaError.fileWriteUnknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)]
        )
        XCTAssertTrue(OutOfSpace.isCause(of: wrapped))
        XCTAssertFalse(OutOfSpace.isCause(of: POSIXError(.EACCES)))
        XCTAssertFalse(OutOfSpace.isCause(of: CocoaError(.fileWriteNoPermission)))
    }
}
