import Foundation

@testable import kmap

/// `/bin/sh` on the Unixes, `cmd` on Windows.
enum TestShell {
    static var path: String {
        #if os(Windows)
        return
            (ProcessInfo.processInfo.environment.variable("ComSpec")
            ?? #"C:\Windows\System32\cmd.exe"#)
        #else
        return "/bin/sh"
        #endif
    }

    static func arguments(_ script: Script) -> [String] {
        #if os(Windows)
        return ["/c", script.cmd]
        #else
        return ["-c", script.sh]
        #endif
    }

    enum Script {
        case twoLines
        /// As the last line of mkgmap often is.
        case withoutTrailingNewline
        case toBothStreams
        /// A reason on the error stream, and a non-zero exit.
        case failWithReason
        case exitSeven
        /// Prints a line of its input.
        case echoWhatWasTyped
        /// For 30 s.
        case sleep
        /// Prints the folder it runs in.
        case printWorkingDirectory
        /// Prints `KMAP_TEST_VALUE` or "unset", then whether there is a PATH.
        case reportEnvironment
        /// From any shell.
        case twoLinesWithCarriageReturns

        var sh: String {
            switch self {
            case .twoLines: return "echo one; echo two"
            case .withoutTrailingNewline: return "printf 'no newline here'"
            case .toBothStreams: return "echo out; echo err 1>&2"
            case .failWithReason: return "echo the reason 1>&2; exit 3"
            case .exitSeven: return "exit 7"
            case .echoWhatWasTyped: return "read line; echo \"got:$line\""
            case .sleep: return "sleep 30"
            case .printWorkingDirectory: return "pwd"
            case .reportEnvironment:
                return "echo ${KMAP_TEST_VALUE:-unset}; echo ${PATH:+path-is-set}"
            case .twoLinesWithCarriageReturns:
                return "printf 'one\\r\\ntwo\\r\\n'"
            }
        }

        var cmd: String {
            switch self {
            case .twoLines: return "echo one& echo two"
            // Prints without a newline. `set /p` exits with 1 at the end of input.
            case .withoutTrailingNewline: return "<nul set /p=no newline here& exit /b 0"
            // Without the brackets the space before `1>&2` is printed.
            case .toBothStreams: return "echo out&(echo err)1>&2"
            case .failWithReason: return "(echo the reason)1>&2& exit /b 3"
            case .exitSeven: return "exit /b 7"
            // `%line%` is expanded before the line runs.
            case .echoWhatWasTyped: return "set /p line=&& echo got:something || echo got:"
            // `timeout` fails without a terminal.
            case .sleep: return "ping -n 31 127.0.0.1 >nul"
            case .printWorkingDirectory: return "cd"
            case .reportEnvironment:
                // An `&` after an `else` belongs to its block.
                return "(if defined KMAP_TEST_VALUE (echo %KMAP_TEST_VALUE%) else (echo unset))"
                    + "&(if defined PATH echo path-is-set)"
            case .twoLinesWithCarriageReturns: return "echo one& echo two"
            }
        }
    }

    /// Not the shell.
    static func echo(_ text: String) -> (executable: String, arguments: [String]) {
        #if os(Windows)
        return (path, ["/c", "echo " + text])
        #else
        return ("/bin/echo", [text])
        #endif
    }

    static var nowhere: String {
        #if os(Windows)
        return #"C:\nowhere\at\all\mkgmap.exe"#
        #else
        return "/nowhere/at/all/mkgmap"
        #endif
    }
}
