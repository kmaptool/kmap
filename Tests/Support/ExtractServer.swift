#if !os(Windows)
import Foundation
import XCTest

@testable import kmap

final class ExtractServer: Sendable {
    let body: Locked<Data>
    let md5: Locked<String?>
    let failing = Locked(false)
    let headFails = Locked(false)
    /// Run once, at the first request for the extract.
    let meanwhile = Locked<(@Sendable () -> Void)?>(nil)
    let fetches = Counter()
    private let server: LoopbackServer

    init(_ bytes: Data) throws {
        body = Locked(bytes)
        md5 = Locked(MD5.hex(of: bytes))
        let (body, md5, failing, headFails, meanwhile, fetches) = (body, md5, failing, headFails, meanwhile, fetches)
        let refusal = LoopbackServer.Reply(status: 404, headers: [("Content-Length", "0")])
        server = try LoopbackServer { request in
            let isExtract = request.path.hasSuffix(".pbf")
            let file: Data
            if isExtract {
                file = body.withLock { $0 }
            } else if let sum = md5.withLock({ $0 }), request.path.hasSuffix(".md5") {
                file = Data("\(sum)  extract.osm.pbf\n".utf8)
            } else {
                return refusal
            }
            if request.method == "HEAD", isExtract, headFails.withLock({ $0 }) { return refusal }
            if isExtract, request.method != "HEAD" {
                fetches.increment()
                meanwhile.withLock { hook in
                    hook?()
                    hook = nil
                }
                if failing.withLock({ $0 }) { return refusal }
            }
            return .serving(file, to: request)
        }
    }

    var url: URL { server.url("/extract-latest.osm.pbf") }

    func stop() { server.stop() }
}
#endif
