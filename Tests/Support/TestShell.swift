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

    static func arguments(_ script: ShellScript) -> [String] {
        #if os(Windows)
        return ["/c", script.cmd]
        #else
        return ["-c", script.sh]
        #endif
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
