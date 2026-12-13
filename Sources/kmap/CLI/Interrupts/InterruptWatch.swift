import Foundation

#if os(Windows)
import WinSDK
#endif

final class InterruptWatch {
    #if os(Windows)
    /// Returning true keeps the process.
    private static let handler: @convention(c) (DWORD) -> WindowsBool = { event in
        Interrupts.arrive(forcing: event == DWORD(CTRL_C_EVENT) || event == DWORD(CTRL_BREAK_EVENT))
        return true
    }

    init(_ action: @escaping @Sendable () -> Void) {
        Interrupts.act(action)
        SetConsoleCtrlHandler(Self.handler, true)
    }

    func stop() { SetConsoleCtrlHandler(Self.handler, false) }
    #else
    private(set) var sources: [DispatchSourceSignal] = []
    private var restores: [() -> Void] = []

    init(_ action: @escaping @Sendable () -> Void) {
        Interrupts.act(action)
        for (number, forcing) in [(SIGINT, true), (SIGTERM, false), (SIGHUP, false)] {
            let previous = signal(number, SIG_IGN)
            // A signal the caller ignores stays ignored: `nohup`. SIG_IGN is 1 on every POSIX.
            guard previous.map({ unsafeBitCast($0, to: Int.self) }) != 1 else { continue }
            restores.append { signal(number, previous) }
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { Interrupts.arrive(forcing: forcing) }
            source.resume()
            sources.append(source)
        }
    }

    func stop() {
        for source in sources { source.cancel() }
        for restore in restores { restore() }
    }
    #endif
}
