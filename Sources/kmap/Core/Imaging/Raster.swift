import CStbImage
import Foundation

/// Decodes PNG, JPEG, BMP and GIF. Not by the system, so that the pixels are the same on every
/// platform.
enum Raster {
    /// Of a picture, checked in its header before memory is allocated.
    static let maximumPixels = 64_000_000
    /// Of a file. The decoder counts in 32 bits.
    static let mostBytes = 64 << 20

    /// Nil for any other format.
    static func decode(_ bytes: [UInt8]) -> Bitmap? {
        guard !bytes.isEmpty, bytes.count <= mostBytes else { return nil }
        return bytes.withUnsafeBufferPointer { buffer in
            let count = Int32(buffer.count)
            var width: Int32 = 0
            var height: Int32 = 0
            var channels: Int32 = 0
            guard stbi_info_from_memory(buffer.baseAddress, count, &width, &height, &channels) == 1, width > 0,
                height > 0,
                Int(width) * Int(height) <= maximumPixels,
                // 4 channels are RGBA, whatever the file has.
                let pixels = stbi_load_from_memory(buffer.baseAddress, count, &width, &height, &channels, 4)
            else { return nil }
            defer { stbi_image_free(pixels) }
            let rgba = UnsafeBufferPointer(start: pixels, count: Int(width) * Int(height) * 4)
            return Bitmap(width: Int(width), height: Int(height), rgba: Array(rgba))
        }
    }

    static func decode(contentsOf url: URL) -> Bitmap? {
        guard FileTools.size(of: url) <= mostBytes, let data = try? Data(contentsOf: url) else { return nil }
        return decode(Array(data))
    }
}
