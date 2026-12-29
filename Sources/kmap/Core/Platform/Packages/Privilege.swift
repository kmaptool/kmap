import Foundation

/// Whether a package manager can run without a password. A prompt would not be visible in the
/// full-screen interface, and a child has no stdin.
enum Privilege: Equatable {
    /// No root is needed, or this process has it.
    case direct
    /// `sudo` asks for no password.
    case passwordlessSudo
    /// `sudo` asks for a password or is absent.
    case wouldAsk

    var canRunUnattended: Bool { self != .wouldAsk }

    static func forInstalling(
        with manager: PackageManager,
        isRoot: Bool = Privilege.isRoot(),
        hasSudo: Bool = ProgramSearch.which("sudo") != nil,
        sudoIsPasswordless: @autoclosure () -> Bool = Privilege.sudoIsPasswordless()
    ) -> Privilege {
        if !manager.needsRoot || isRoot { return .direct }
        return hasSudo && sudoIsPasswordless() ? .passwordlessSudo : .wouldAsk
    }

    /// False on Windows, where winget needs no elevation.
    static func isRoot() -> Bool {
        #if os(Windows)
        return false
        #else
        return getuid() == 0
        #endif
    }

    static func sudoIsPasswordless(
        runner: (String, [String]) -> Int32? = { ProcessProbe.exitCode($0, $1, timeout: 5) }
    ) -> Bool {
        guard let sudo = ProgramSearch.which("sudo") else { return false }
        // With -n sudo fails instead of asking.
        return runner(sudo, ["-n", "true"]) == 0
    }
}
