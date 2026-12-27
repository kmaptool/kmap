#if !os(Windows)
import Foundation
import XCTest

@testable import kmap

final class ExtractServer: Sendable {
    let body: Locked<Data>
    let md5: Locked<String?>
    let failing = Locked(false)
    let headFails = Locked(false)
    let latestIsGone = Locked(false)
    /// The checksum is not answered meanwhile.
    let isMute = Locked(false)
    /// The date at each HEAD in turn, the last one from then on.
    let dates = Locked([LoopbackServer.Reply.modified])
    /// Run once, at the first request for the extract.
    let meanwhile = Locked<(@Sendable () -> Void)?>(nil)
    let fetches = Counter()
    private let server: LoopbackServer

    init(_ bytes: Data) throws {
        body = Locked(bytes)
        md5 = Locked(MD5.hex(of: bytes))
        let (body, md5, failing, headFails, meanwhile, fetches) = (body, md5, failing, headFails, meanwhile, fetches)
        let (latestIsGone, isMute, dates) = (latestIsGone, isMute, dates)
        let refusal = LoopbackServer.Reply(status: 404, headers: [("Content-Length", "0")])
        server = try LoopbackServer { request in
            let isExtract = request.path.hasSuffix(".pbf")
            if request.path.contains("latest"), latestIsGone.withLock({ $0 }) { return refusal }
            while !isExtract, isMute.withLock({ $0 }) { usleep(10_000) }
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
            let modified = dates.withLock { dates in
                defer { if request.method == "HEAD", dates.count > 1 { dates.removeFirst() } }
                return dates[0]
            }
            return .serving(file, to: request, modified: modified)
        }
    }

    var url: URL { server.url("/extract-latest.osm.pbf") }

    func stop() {
        isMute.withLock { $0 = false }
        server.stop()
    }
}
#endif
