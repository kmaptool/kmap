import Foundation

/// A dialog of Windows by a script of PowerShell.
struct PowerShellDialog {
    let wanted: FilePickerWanted
    let title: String
    /// A path of Windows.
    let start: String?

    /// The script is encoded, as quotes and backslashes do not survive the way from WSL to Windows.
    var arguments: [String] {
        ["-NoProfile", "-NonInteractive", "-Sta", "-EncodedCommand", Self.encoded(script)]
    }

    private var script: String {
        var lines = [
            // The progress would be added to the output as XML.
            "$ProgressPreference = 'SilentlyContinue'",
            "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8",
            "Add-Type -AssemblyName System.Windows.Forms"
        ]
        let answer: String
        switch wanted {
        case .file(let extensions):
            lines.append("$d = New-Object System.Windows.Forms.OpenFileDialog")
            lines.append("$d.Title = \(Self.quoted(title))")
            if !extensions.isEmpty {
                let patterns = extensions.map { "*.\($0)" }.joined(separator: ";")
                lines.append("$d.Filter = \(Self.quoted("Supported|\(patterns)|All files|*.*"))")
            }
            if let start { lines.append("$d.InitialDirectory = \(Self.quoted(start))") }
            answer = "$d.FileName"
        case .directory:
            lines.append("$d = New-Object System.Windows.Forms.FolderBrowserDialog")
            lines.append("$d.Description = \(Self.quoted(title))")
            if let start { lines.append("$d.SelectedPath = \(Self.quoted(start))") }
            answer = "$d.SelectedPath"
        }
        lines.append(
            "if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { [Console]::Out.Write(\(answer)) }"
        )
        return lines.joined(separator: "\n")
    }

    /// In base64 of UTF-16, little-endian, as `-EncodedCommand` takes it.
    static func encoded(_ script: String) -> String {
        Data(script.utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }).base64EncodedString()
    }

    /// In single quotes only the quote itself is special, and is doubled.
    private static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "''") + "'"
    }
}
