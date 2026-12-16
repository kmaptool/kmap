import Foundation

enum BlockCutter {
    static func blobs<Block: ElementBlock & ~Copyable>(
        _ type: Block.Type,
        of slices: [Block.Run.Slice]
    ) -> [BlobPiece] {
        let count = slices.reduce(0) { $0 + $1.range.count }
        var blobs: [BlobPiece] = []
        var block = Block(count: count)
        var words = RunWords()
        for (run, range) in slices {
            words.open(run.strings)
            var at = range.lowerBound
            while at < range.upperBound {
                if block.isFull {
                    blobs.append(block.blob())
                    block = Block(count: count)
                    words.open(run.strings)
                }
                at = block.add(run, at..<range.upperBound, &words)
            }
        }
        if !block.isEmpty { blobs.append(block.blob()) }
        return blobs
    }
}
