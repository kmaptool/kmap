/// A picture in RGBA, 8 bits per channel, the alpha not premultiplied. Rows from the top.
struct Bitmap: Equatable {
    let width: Int
    let height: Int
    /// `width * height * 4` bytes.
    var rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    init(width: Int, height: Int) {
        self.init(width: width, height: height, rgba: [UInt8](repeating: 0, count: max(0, width * height * 4)))
    }

    var isEmpty: Bool { width <= 0 || height <= 0 }
}
