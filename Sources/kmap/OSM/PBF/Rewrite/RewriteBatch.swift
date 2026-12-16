import Foundation

struct RewriteBatch {
    typealias Item = (header: UnsafeRawBufferPointer, blob: UnsafeRawBufferPointer, isData: Bool)
    private typealias Ready = (block: RewriteBlock, rebuilt: RebuiltBlock?)

    private let width: Int
    private var items: [Item] = []
    private var ready: [Ready?]
    private var blobs: [InflatedBlob]
    private var buffers: [DecodeBuffers]
    private var failures: [Error?]

    init(width: Int) {
        self.width = width
        items.reserveCapacity(width)
        ready = [Ready?](repeating: nil, count: width)
        blobs = [InflatedBlob](repeating: InflatedBlob(), count: width)
        buffers = (0..<width).map { _ in DecodeBuffers() }
        failures = [Error?](repeating: nil, count: width)
    }

    var isEmpty: Bool { items.isEmpty }
    var isFull: Bool { items.count == width }

    mutating func add(_ item: Item) { items.append(item) }

    mutating func write(with rebuilder: BlockRebuilder, into output: inout RewriteOutput) throws {
        let items = items
        try blobs.withUnsafeMutableBufferPointer { blobs in
            try buffers.withUnsafeMutableBufferPointer { buffers in
                try ready.withUnsafeMutableBufferPointer { ready in
                    try Lanes.each(items.count, failures: &failures) { i in
                        ready[i] = nil
                        guard items[i].isData else { return }
                        try blobs[i].inflate(items[i].blob)
                        let block = try blobs[i].withBytes {
                            try RewriteBlock($0, buffers: &buffers[i], labels: rebuilder.labels)
                        }
                        ready[i] = (block, rebuilder.rebuild(block))
                    }
                }
            }
        }
        for (i, item) in items.enumerated() {
            if let (block, rebuilt) = ready[i] {
                try output.write(rebuilt, of: block, header: item.header, blob: item.blob)
            } else {
                output.copy(header: item.header, blob: item.blob)
            }
        }
        self.items.removeAll(keepingCapacity: true)
    }
}
