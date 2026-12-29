import Foundation

/// The text that a dialog program printed.
enum FilePickerAnswer {
    /// Nil for a cancelled dialog, which each program reports in its own way, and for a failed
    /// program.
    static func path(
        from output: String,
        by dialect: FilePickerDialect,
        toLinux: (String) -> String? = { WSLPaths.linuxPath(fromWindows: $0) }
    ) -> URL? {
        let lines = dialect == .powershell ? withoutCLIXML(output) : TextLines.of(output)
        let line = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        guard let line else { return nil }
        // Nil for a network share.
        if dialect == .powershell { return toLinux(line).map { URL(fileURLWithPath: $0) } }
        guard line.hasPrefix("/") else { return nil }
        // osascript ends a folder with a slash.
        return URL(fileURLWithPath: line.count > 1 && line.hasSuffix("/") ? String(line.dropLast()) : line)
    }

    /// PowerShell writes messages into a pipe as XML, `<Objs ...>`, on the line of the path.
    private static func withoutCLIXML(_ output: String) -> [String] {
        let text = output.range(of: "<Objs ").map { String(output[..<$0.lowerBound]) } ?? output
        return TextLines.of(text).filter { !$0.hasPrefix("#< CLIXML") }
    }
}
