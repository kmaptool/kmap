import Foundation

/// Reads a file on a server for 1 run.
struct RemoteFileReader: ByteSource {
    let file: RemoteFile
    /// Of the run.
    let server: ServerRecord
    let log: Log
    /// The one that all the ranges are of.
    let copy: RemoteCopy

    init(file: RemoteFile, server: ServerRecord, log: Log) {
        self.file = file
        self.server = server
        self.log = log
        copy = file.copy
    }

    func bytes(at offset: Int64, count: Int) async throws -> Data {
        try await file.bytes(at: offset, count: count, of: copy, server: server, log: log)
    }

    func forget() { file.forget() }
}
