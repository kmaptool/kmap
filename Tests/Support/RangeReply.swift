#if !os(Windows)
import Foundation

extension LoopbackServer.Reply {
    static let modified = "Tue, 06 Oct 2026 20:00:00 GMT"

    static func serving(_ file: Data, to request: LoopbackServer.Request, modified: String = modified) -> Self {
        var headers = [("Content-Length", "\(file.count)"), ("Last-Modified", modified), ("Accept-Ranges", "bytes")]
        if request.method == "HEAD" { return .init(status: 200, headers: headers) }
        guard let range = request.header("Range"), let dash = range.firstIndex(of: "-"),
            let from = Int(range.dropFirst("bytes=".count).prefix(upTo: dash))
        else { return .init(status: 200, headers: headers, body: file) }
        let to = Int(range[range.index(after: dash)...]) ?? file.count - 1
        let slice = file.subdata(in: from..<min(to + 1, file.count))
        headers[0] = ("Content-Length", "\(slice.count)")
        headers.append(("Content-Range", "bytes \(from)-\(from + slice.count - 1)/\(file.count)"))
        return .init(status: 206, headers: headers, body: slice)
    }
}
#endif
