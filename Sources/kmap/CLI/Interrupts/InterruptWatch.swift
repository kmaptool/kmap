import Foundation

#if os(Windows)
import WinSDK
#endif

final class InterruptWatch {
    #if os(Windows)
    /// 1 watch at a time: the handler captures nothing.
    private static let fired = Locked(false)
    /// Returning true keeps the process.
    private static let handler: @convention(c) (DWORD) -> WindowsBool = { event in
        fired.withLock { $0 = true }
        Interrupts.arrive(forcing: event == DWORD(CTRL_C_EVENT) || event == DWORD(CTRL_BREAK_EVENT))
        return true
    }
    #else
    private(set) var sources: [DispatchSourceSignal] = []
    private let fired = Locked(false)
    private var restores: [() -> Void] = []
    #endif

    #if os(Windows)
    init(_ action: @escaping @Sendable () -> Void) {
        Self.fired.withLock { $0 = false }
        Interrupts.act(action)
        SetConsoleCtrlHandler(Self.handler, true)
    }

    /// After a stop the program ends: a 2nd Ctrl+C before its end would end it before its tools.
    func stop() {
        if Self.fired.withLock({ $0 }) { SetConsoleCtrlHandler(nil, true) }
        SetConsoleCtrlHandler(Self.handler, false)
    }
    #else
    init(_ action: @escaping @Sendable () -> Void) {
        Interrupts.act(action)
        for (number, forcing) in [(SIGINT, true), (SIGTERM, false), (SIGHUP, false)] {
            let previous = signal(number, SIG_IGN)
            // A signal the caller ignores stays ignored: `nohup`. SIG_IGN is 1 on every POSIX.
            guard previous.map({ unsafeBitCast($0, to: Int.self) }) != 1 else { continue }
            restores.append { signal(number, previous) }
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { [fired] in
                fired.withLock { $0 = true }
                Interrupts.arrive(forcing: forcing)
            }
            source.resume()
            sources.append(source)
        }
    }

    /// After a stop the program ends, and the signals stay ignored: a 2nd Ctrl+C before its end
    /// would end it before its tools.
    func stop() {
        for source in sources { source.cancel() }
        guard !fired.withLock({ $0 }) else { return }
        for restore in restores { restore() }
    }
    #endif
}
