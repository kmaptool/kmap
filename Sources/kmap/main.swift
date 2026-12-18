import Foundation

#if canImport(Glibc)
import Glibc
#elseif os(Windows)
import WinSDK
#endif

#if !os(Windows)
// A reader that closes the pipe early, as `| head` does, fails the write and not the run:
// a build stopped by the signal would leave its tools running.
signal(SIGPIPE, SIG_IGN)
#endif

Paths.bootstrap()

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.isEmpty {
    // No `isatty` check: under WSL the console may not be attached yet at startup.
    // A missing terminal is detected during the loop, see `Terminal.inputHasEnded`.
    await App().run()
    // A tool of a cancelled build may still be running.
    ProgramEnd.clear()
} else {
    let status = await CLI.run(arguments)
    // The watch of the command is over, so a 2nd Ctrl+C or the 2nd hang-up of a closed terminal
    // would end kmap before its tools. They get their 2 s.
    #if os(Windows)
    SetConsoleCtrlHandler(nil, true)
    #else
    for number in [SIGINT, SIGTERM, SIGHUP] { signal(number, SIG_IGN) }
    #endif
    ProgramEnd.clear()
    exit(status)
}
