import Foundation
import XCTest

#if !os(Windows)
/// As on a full disk: no file can be written.
func withoutRoom<T>(_ body: () -> T) throws -> T {
    let former = signal(SIGXFSZ, SIG_IGN)
    var limit = rlimit()
    #if canImport(Glibc)
    let fileSize = __rlimit_resource_t(RLIMIT_FSIZE.rawValue)
    #else
    let fileSize = RLIMIT_FSIZE
    #endif
    getrlimit(fileSize, &limit)
    let usual = limit
    limit.rlim_cur = 0
    setrlimit(fileSize, &limit)
    let value = body()
    let trial = FileManager.default.temporaryDirectory.appendingPathComponent("room-\(UUID().uuidString)")
    let plain = Result { try Data([1]).write(to: trial) }
    limit = usual
    setrlimit(fileSize, &limit)
    signal(SIGXFSZ, former)
    try? FileManager.default.removeItem(at: trial)
    if case .success = plain { throw XCTSkip("the limit of the file size is not kept here, as on WSL1") }
    return value
}
#endif
