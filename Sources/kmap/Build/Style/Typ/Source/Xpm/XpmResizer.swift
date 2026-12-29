/// A picture on another grid, cropped or padded.
struct XpmResizer {
    let block: XpmBlock
    let width: Int
    let height: Int

    private var pads: Bool { width > block.width || height > block.height }

    func resized(clearAt: Int?) -> XpmBlock {
        // A true-colour picture has no palette and is not resized.
        guard width > 0, height > 0, !block.palette.isEmpty, let (palette, clear) = paletteWithClear(at: clearAt)
        else { return block }
        let step = max(1, block.charsPerPixel)
        let blank = String(repeating: clear, count: width)
        let rows = (0..<height).map { y in
            y < block.rows.count && y < block.height ? row(block.rows[y], step: step, clear: clear) : blank
        }
        return XpmBlock(
            width: width,
            height: height,
            declaredColours: palette.count,
            charsPerPixel: step,
            palette: palette,
            rows: rows
        )
    }

    /// The palette and the key to pad with. Nil where a transparent entry has no room. A crop needs
    /// none.
    private func paletteWithClear(at wanted: Int?) -> (palette: [(key: String, colour: String?)], key: String)? {
        var palette = block.palette
        let named = wanted.flatMap { palette.indices.contains($0) && palette[$0].colour == nil ? $0 : nil }
        if let at = named ?? palette.firstIndex(where: { $0.colour == nil }) { return (palette, palette[at].key) }
        guard pads else { return (palette, palette[0].key) }
        guard palette.count < XpmBlock.mostColours else { return nil }
        // Of 1 key more than the palette has, at least 1 is free, if the width allows.
        let used = Set(palette.map(\.key))
        let keyWidth = max(1, block.charsPerPixel)
        let free = (0...palette.count).lazy.map { XpmKey.key($0, width: keyWidth) }.first { !used.contains($0) }
        guard let free else { return nil }
        palette.append((key: free, colour: nil))
        return (palette, free)
    }

    private func row(_ row: String, step: Int, clear: String) -> String {
        var line = ""
        var index = row.startIndex
        for x in 0..<width {
            if x < block.width, index < row.endIndex {
                let next = row.index(index, offsetBy: step, limitedBy: row.endIndex) ?? row.endIndex
                line += row[index..<next]
                index = next
            } else {
                line += clear
            }
        }
        return line
    }
}
