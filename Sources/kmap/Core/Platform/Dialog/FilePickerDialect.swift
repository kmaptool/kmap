import Foundation

/// A program that shows a dialog, by its command line.
enum FilePickerDialect: String {
    /// On macOS.
    case osascript
    /// The dialogs of Windows, from WSL.
    case powershell
    case zenity
    case kdialog
    case qarma

    func arguments(
        for wanted: FilePickerWanted,
        startingAt start: URL?,
        prompt: String,
        windowsPath: (URL) -> String? = { WSLPaths.windowsPath(for: $0) }
    ) -> [String] {
        // It goes into quoted strings.
        let title = prompt.replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\n", with: " ")
        switch self {
        case .osascript:
            return ["-e", "POSIX path of (\(Self.appleScript(for: wanted, startingAt: start, title: title)))"]
        case .powershell:
            return PowerShellDialog(wanted: wanted, title: title, start: start.flatMap(windowsPath)).arguments
        case .zenity, .qarma:
            return Self.zenityArguments(for: wanted, startingAt: start, title: title)
        case .kdialog:
            let location = start?.path ?? "."
            switch wanted {
            case .directory:
                return ["--getexistingdirectory", location, "--title", title]
            case .file(let extensions):
                let patterns = extensions.isEmpty ? "*" : Self.patterns(extensions)
                return ["--getopenfilename", location, patterns, "--title", title]
            }
        }
    }

    private static func appleScript(
        for wanted: FilePickerWanted,
        startingAt start: URL?,
        title: String
    ) -> String {
        var script: String
        switch wanted {
        case .directory:
            script = "choose folder with prompt \"\(title)\""
        case .file(let extensions):
            script = "choose file with prompt \"\(title)\""
            if !extensions.isEmpty {
                script += " of type {\(extensions.map { "\"\($0)\"" }.joined(separator: ", "))}"
            }
        }
        if let start {
            let quoted = start.path.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            script += " default location POSIX file \"\(quoted)\""
        }
        return script
    }

    private static func zenityArguments(
        for wanted: FilePickerWanted,
        startingAt start: URL?,
        title: String
    ) -> [String] {
        var out = ["--file-selection", "--title=\(title)"]
        if wanted == .directory { out.append("--directory") }
        // With a slash at the end the dialog opens in the folder.
        if let start { out.append("--filename=\(start.path)\(start.hasDirectoryPath ? "/" : "")") }
        if case .file(let extensions) = wanted, !extensions.isEmpty {
            out.append("--file-filter=\(patterns(extensions))")
        }
        return out
    }

    private static func patterns(_ extensions: [String]) -> String {
        extensions.map { "*.\($0)" }.joined(separator: " ")
    }
}
