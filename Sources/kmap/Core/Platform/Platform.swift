import Foundation

/// The host platform. WSL is apart from Linux, as its file dialog, file manager and removable media
/// are those of Windows.
enum Platform: Equatable {
    case macOS
    case linux
    /// Linux in Windows Subsystem for Linux.
    case wsl
    /// Windows, with no Linux under it.
    case windows

    static let current: Platform = detect()

    var isWSL: Bool { self == .wsl }

    /// Paths with drive letters and backslashes, and a PATH divided by semicolons.
    var usesWindowsPaths: Bool { self == .windows }

    /// Between the folders of PATH, and the entries of a Java classpath.
    var listSeparator: String { usesWindowsPaths ? ";" : ":" }

    static func detect(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        osRelease: @autoclosure () -> String? = readOSRelease()
    ) -> Platform {
        #if canImport(Darwin)
        return .macOS
        #elseif os(Windows)
        return .windows
        #else
        // Set by WSL for every shell it starts.
        if environment["WSL_DISTRO_NAME"] != nil || environment["WSL_INTEROP"] != nil {
            return .wsl
        }
        // For a process started without a login shell, which lacks the variables. A kernel by
        // Microsoft has the name in its release.
        if let release = osRelease()?.lowercased(),
            release.contains("microsoft") || release.contains("wsl")
        {
            return .wsl
        }
        return .linux
        #endif
    }

    static func readOSRelease() -> String? {
        try? String(contentsOf: URL(fileURLWithPath: "/proc/sys/kernel/osrelease"), encoding: .utf8)
    }
}
