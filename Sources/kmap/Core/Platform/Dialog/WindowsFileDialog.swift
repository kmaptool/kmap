#if os(Windows)
import Foundation
import WinSDK

/// The dialogs of Windows, from this process: a child would share the console and may change its
/// code page, font and size.
enum WindowsFileDialog {
    /// For the callback of the folder dialog, which can capture nothing. Only 1 dialog is open at a
    /// time.
    nonisolated(unsafe) private static var startSelection: [WCHAR] = []

    private static let selectStart: BFFCALLBACK = { window, message, _, _ in
        guard message == UINT(BFFM_INITIALIZED), !startSelection.isEmpty else { return 0 }
        startSelection.withUnsafeBufferPointer { start in
            guard let folder = start.baseAddress else { return }
            _ = SendMessageW(
                window,
                UINT(BFFM_SETSELECTIONW),
                WPARAM(1),
                LPARAM(Int(bitPattern: UnsafeRawPointer(folder)))
            )
        }
        return 0
    }

    /// Nil when cancelled.
    static func file(extensions: [String], startingAt start: String?, title: String) -> String? {
        // For the places of the shell. The dialog works without it, so a failure is ignored.
        let ole = OleInitialize(nil)
        defer { if ole >= 0 { OleUninitialize() } }

        var chosen = [WCHAR](repeating: 0, count: 4096)
        return chosen.withUnsafeMutableBufferPointer { file -> String? in
            filterList(extensions).withUnsafeBufferPointer { patterns -> String? in
                wide(title).withUnsafeBufferPointer { caption -> String? in
                    var options = OPENFILENAMEW()
                    options.lStructSize = DWORD(MemoryLayout<OPENFILENAMEW>.size)
                    options.hwndOwner = owner()
                    options.lpstrFile = file.baseAddress
                    options.nMaxFile = DWORD(file.count)
                    options.lpstrFilter = patterns.baseAddress
                    options.nFilterIndex = 1
                    options.lpstrTitle = caption.baseAddress
                    // NOCHANGEDIR: the current folder of this process stays.
                    options.Flags = DWORD(
                        OFN_EXPLORER | OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST
                            | OFN_NOCHANGEDIR | OFN_HIDEREADONLY
                    )
                    func shown() -> String? { GetOpenFileNameW(&options) ? answer(in: file) : nil }
                    guard let start else { return shown() }
                    return wide(start).withUnsafeBufferPointer { directory -> String? in
                        options.lpstrInitialDir = directory.baseAddress
                        return shown()
                    }
                }
            }
        }
    }

    /// Nil when cancelled.
    static func directory(startingAt start: String?, title: String) -> String? {
        // The resizable dialog of BIF_USENEWUI needs OLE.
        let ole = OleInitialize(nil)
        defer { if ole >= 0 { OleUninitialize() } }

        startSelection = start.map(wide) ?? []
        defer { startSelection = [] }

        var display = [WCHAR](repeating: 0, count: Int(MAX_PATH) + 1)
        return wide(title).withUnsafeBufferPointer { caption -> String? in
            display.withUnsafeMutableBufferPointer { shown -> String? in
                var info = BROWSEINFOW()
                info.hwndOwner = owner()
                info.pszDisplayName = shown.baseAddress
                info.lpszTitle = caption.baseAddress
                info.ulFlags = UINT(BIF_RETURNONLYFSDIRS | (ole >= 0 ? BIF_USENEWUI : 0))
                if !startSelection.isEmpty { info.lpfn = selectStart }
                guard let list = SHBrowseForFolderW(&info) else { return nil }
                defer { CoTaskMemFree(list) }

                var path = [WCHAR](repeating: 0, count: Int(MAX_PATH) + 1)
                return SHGetPathFromIDListW(list, &path) ? answer(in: path) : nil
            }
        }
    }

    /// The window of the console. Nil where it is hidden, as under a tabbed terminal: the dialog
    /// would open behind the others.
    private static func owner() -> HWND? {
        guard let window = GetConsoleWindow(), IsWindowVisible(window) else { return nil }
        return window
    }

    private static func answer<Buffer: Collection>(in buffer: Buffer) -> String? where Buffer.Element == WCHAR {
        let text = buffer.prefix { $0 != 0 }
        return text.isEmpty ? nil : String(decoding: text, as: UTF16.self)
    }

    /// Pairs of a label and patterns, each with a null at the end, and 1 more null.
    private static func filterList(_ extensions: [String]) -> [WCHAR] {
        var texts = [t("all files"), "*.*"]
        if !extensions.isEmpty {
            texts = [t("supported files"), extensions.map { "*.\($0)" }.joined(separator: ";")] + texts
        }
        return texts.flatMap(wide) + [0]
    }

    /// With a null at the end.
    private static func wide(_ text: String) -> [WCHAR] { Array(text.utf16) + [0] }
}
#endif
