import Foundation

#if os(Windows)
import WinSDK
#endif

/// UTF-8 for the run: at the OEM page of the Windows console dashes and dots are mojibake.
struct ConsoleCodePage {
    #if os(Windows)
    /// For an exit that skips the `defer`.
    private static let found = Locked<ConsoleCodePage?>(nil)

    private let input: UINT
    private let output: UINT

    static func utf8() -> ConsoleCodePage {
        let saved = ConsoleCodePage(input: GetConsoleCP(), output: GetConsoleOutputCP())
        found.withLock { $0 = saved }
        SetConsoleCP(UINT(CP_UTF8))
        SetConsoleOutputCP(UINT(CP_UTF8))
        return saved
    }

    static func restoreFound() { found.withLock { $0 }?.restore() }

    func restore() {
        SetConsoleCP(input)
        SetConsoleOutputCP(output)
    }
    #else
    static func utf8() -> ConsoleCodePage { ConsoleCodePage() }
    static func restoreFound() {}
    func restore() {}
    #endif
}
