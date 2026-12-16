import Foundation

struct PBFWriter {
    private let stream: BlobStream

    init(to url: URL) throws {
        stream = try BlobStream(to: url)
    }

    var writeFailure: Error? { stream.failure }

    var landed: Bool { stream.landed }

    /// mkgmap takes the ground of a tile from `bbox`.
    func header(bbox: BBox? = nil) {
        let payload = PBFHeader.block(box: bbox)
        stream.submit { [.toCompress(kind: PBFSchema.headerBlob, payload: payload)] }
    }

    func nodes(_ batch: [PBFNode]) {
        guard !batch.isEmpty else { return }
        stream.submit {
            let run = NodeRun(batch)
            return BlockCutter.blobs(NodeBlock.self, of: NodeRun.ascending([(run, run.rows.indices)]))
        }
    }

    /// Sorted where their ids do not ascend.
    func nodes(runs: [NodeRun.Slice]) {
        guard runs.contains(where: { !$0.range.isEmpty }) else { return }
        stream.submit { BlockCutter.blobs(NodeBlock.self, of: NodeRun.ascending(runs)) }
    }

    func ways(_ batch: [PBFWay]) {
        guard !batch.isEmpty else { return }
        stream.submit {
            let run = WayRun(batch)
            return BlockCutter.blobs(WayBlock.self, of: [(run, run.rows.indices)])
        }
    }

    func ways(runs: [WayRun.Slice]) {
        guard runs.contains(where: { !$0.range.isEmpty }) else { return }
        stream.submit { BlockCutter.blobs(WayBlock.self, of: runs) }
    }

    func relations(_ batch: [PBFRelation]) {
        guard !batch.isEmpty else { return }
        stream.submit {
            let run = RelationRun(batch)
            return BlockCutter.blobs(RelationBlock.self, of: [(run, run.rows.indices)])
        }
    }

    func relations(_ run: RelationRun) {
        guard !run.rows.isEmpty else { return }
        stream.submit { BlockCutter.blobs(RelationBlock.self, of: [(run, run.rows.indices)]) }
    }

    func copy(header: UnsafeRawBufferPointer, blob: UnsafeRawBufferPointer) {
        // The file may be unmapped later.
        let header = Array(header), blob = Array(blob)
        stream.submit { [.copied(header: header, blob: blob)] }
    }

    func finish() throws { try stream.finish() }
}
