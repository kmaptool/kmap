import Foundation

/// On Windows `FileHandle.nullDevice` is no real handle, and a grandchild inherits nothing.
enum ChildStreams {
    /// The terminal is in raw mode, and no question could be answered.
    static var empty: FileHandle {
        #if os(Windows)
        return FileHandle(forReadingAtPath: "NUL") ?? FileHandle.nullDevice
        #else
        return FileHandle.nullDevice
        #endif
    }

    static var discarded: FileHandle {
        #if os(Windows)
        return FileHandle(forWritingAtPath: "NUL") ?? FileHandle.nullDevice
        #else
        return FileHandle.nullDevice
        #endif
    }
}
