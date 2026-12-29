import Foundation

enum RemovableMedia {
    /// The folders in which volumes are mounted. None on Windows, where a volume is a drive letter.
    static func roots(
        _ platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        switch platform {
        case .macOS: return ["/Volumes"]
        // The drives of Windows are under /mnt.
        case .wsl: return ["/mnt", "/media"]
        case .windows: return []
        case .linux:
            // Used by udisks2 and by distributions with systemd, by the name of the user.
            let user = environment["USER"] ?? environment["LOGNAME"] ?? ""
            let own = user.isEmpty ? [] : ["/media/" + user, "/run/media/" + user]
            return own + ["/media", "/run/media", "/mnt"]
        }
    }

    static func volumes(
        _ platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        contents: (String) -> [String] = { root in
            ((try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []).sorted()
        },
        exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> [URL] {
        if platform.usesWindowsPaths {
            return windowsDrives(exists: exists).map { URL(fileURLWithPath: $0, isDirectory: true) }
        }
        var seen = Set<String>()
        return roots(platform, environment: environment).flatMap { root in
            contents(root).filter { !$0.hasPrefix(".") }.map { root + "/" + $0 }
        }
        .filter { seen.insert($0).inserted }
        .map { URL(fileURLWithPath: $0) }
    }

    /// As root paths. Without A and B, as a check of an empty floppy drive may open a system
    /// dialog.
    static func windowsDrives(exists: (String) -> Bool) -> [String] {
        "CDEFGHIJKLMNOPQRSTUVWXYZ".map { "\($0):\\" }.filter(exists)
    }
}
