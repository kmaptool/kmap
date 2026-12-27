import Foundation

enum Pool {
    /// Frees after `body` what Foundation made in it. On Apple systems the blocks read from a file
    /// otherwise stay until the end of the thread's work.
    static func drained<T>(_ body: () throws -> T) rethrows -> T {
        #if canImport(ObjectiveC)
        try autoreleasepool(invoking: body)
        #else
        try body()
        #endif
    }
}
