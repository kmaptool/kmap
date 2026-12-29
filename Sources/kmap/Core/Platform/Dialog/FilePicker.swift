import Foundation

/// The file dialog of the system: shown by kmap on Windows, by another program elsewhere.
enum FilePicker {
    /// False without a display or a program for it.
    static var isAvailable: Bool {
        #if os(Windows)
        return true
        #else
        return FilePickerHelper.find() != nil
        #endif
    }

    /// Returns when the dialog closes.
    /// - Returns: nil when cancelled or not available.
    static func choose(_ wanted: FilePickerWanted, startingAt start: URL? = nil, prompt: String) -> URL? {
        // In a test nobody would close it.
        guard !TestRun.isOn else { return nil }
        // The program shares the terminal, and the screen has to be drawn again after a dialog.
        Terminal.shared?.lend()
        defer { Terminal.shared?.reclaim() }
        #if os(Windows)
        let start = start?.nativePath
        let chosen: String?
        switch wanted {
        case .file(let extensions):
            chosen = WindowsFileDialog.file(extensions: extensions, startingAt: start, title: prompt)
        case .directory:
            chosen = WindowsFileDialog.directory(startingAt: start, title: prompt)
        }
        return chosen.map { URL(fileURLWithPath: $0) }
        #else
        guard let helper = FilePickerHelper.find() else { return nil }
        let arguments = helper.dialect.arguments(for: wanted, startingAt: start, prompt: prompt)
        return ProcessProbe.capture(helper.path, arguments, timeout: 600)
            .flatMap { FilePickerAnswer.path(from: $0, by: helper.dialect) }
        #endif
    }
}
