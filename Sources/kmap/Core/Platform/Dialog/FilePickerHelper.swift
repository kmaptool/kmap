import Foundation

/// The program that shows the dialog, except on Windows.
struct FilePickerHelper: Equatable {
    private static let ofLinux: [FilePickerDialect] = [.zenity, .kdialog, .qarma]

    let path: String
    let dialect: FilePickerDialect

    static func find(
        on platform: Platform = Platform.current,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        exists: (String) -> Bool = { FileTools.isExecutable($0) }
    ) -> FilePickerHelper? {
        func which(_ name: String) -> String? {
            ProgramSearch.which(name, environment: environment, on: platform, exists: exists)
        }
        switch platform {
        case .windows: return nil
        case .macOS:
            let path = "/usr/bin/osascript"
            return exists(path) ? FilePickerHelper(path: path, dialect: .osascript) : nil
        case .wsl:
            // Shows the drives of Windows, removable ones too. Absent where wsl.conf turns it off.
            if let path = which("powershell.exe") { return FilePickerHelper(path: path, dialect: .powershell) }
        case .linux: break
        }
        // Without a display these programs hang.
        guard environment["DISPLAY"] != nil || environment["WAYLAND_DISPLAY"] != nil else { return nil }
        return ofLinux.firstResult { dialect in
            which(dialect.rawValue).map { FilePickerHelper(path: $0, dialect: dialect) }
        }
    }
}
