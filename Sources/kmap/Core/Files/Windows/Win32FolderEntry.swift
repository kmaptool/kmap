#if os(Windows)
import WinSDK

struct Win32FolderEntry {
    let name: String
    let path: String
    let isDirectory: Bool
    let isLink: Bool

    /// Not recursive.
    static func all(in folder: String) throws -> [Win32FolderEntry] {
        var found = WIN32_FIND_DATAW()
        let search = (folder + "\\*").withCString(encodedAs: UTF16.self) { FindFirstFileW($0, &found) }
        guard let search, search != INVALID_HANDLE_VALUE else { throw Win32FileFailure("list", folder) }
        defer { FindClose(search) }
        var out: [Win32FolderEntry] = []
        repeat {
            let name = withUnsafePointer(to: &found.cFileName) {
                $0.withMemoryRebound(to: WCHAR.self, capacity: Int(MAX_PATH)) {
                    String(decodingCString: $0, as: UTF16.self)
                }
            }
            guard name != "." && name != ".." else { continue }
            out.append(
                Win32FolderEntry(
                    name: name,
                    path: folder + "\\" + name,
                    isDirectory: found.dwFileAttributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0,
                    isLink: found.dwFileAttributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0
                )
            )
        } while FindNextFileW(search, &found)
        let end = GetLastError()
        guard end == DWORD(ERROR_NO_MORE_FILES) else { throw Win32FileFailure("list", folder, code: end) }
        return out
    }
}
#endif
