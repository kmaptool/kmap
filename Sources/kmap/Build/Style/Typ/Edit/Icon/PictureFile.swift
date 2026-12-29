import Foundation

// TIFF, HEIC and SVG, which stb does not read. SVG is only of AppKit.
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif
#if canImport(AppKit)
import AppKit
#endif

/// A picture file as pixels: PNG, JPEG, BMP and GIF by stb on every platform, others by the system
/// where it can.
struct PictureFile {
    let bitmap: Bitmap
    /// The size of the file. A vector drawing has a bitmap of another size.
    let nominal: (width: Int, height: Int)

    /// - Parameter wanted: the grid for a vector file. Others are read in their own size.
    static func read(_ url: URL, wanted size: Int) -> PictureFile? {
        if let bitmap = Raster.decode(contentsOf: url) {
            return PictureFile(bitmap: bitmap, nominal: (bitmap.width, bitmap.height))
        }
        #if canImport(ImageIO)
        if let picture = readByImageIO(url) { return picture }
        #endif
        #if canImport(AppKit)
        return readByAppKit(url, wanted: size)
        #else
        return nil
        #endif
    }

    #if canImport(ImageIO)
    private static func readByImageIO(_ url: URL) -> PictureFile? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        let bitmap = drawn(width: image.width, height: image.height) { context in
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bitmap.map { PictureFile(bitmap: $0, nominal: (image.width, image.height)) }
    }

    /// Straight RGBA in sRGB: the colour space of the display would shift the colours.
    private static func drawn(width: Int, height: Int, _ body: (CGContext) -> Void) -> Bitmap? {
        guard width > 0, height > 0, width * height <= Raster.maximumPixels else { return nil }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let drew = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard
                let context = CGContext(
                    data: raw.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else { return false }
            context.interpolationQuality = .none
            context.setShouldAntialias(false)
            body(context)
            return true
        }
        guard drew else { return nil }
        // Core Graphics gives premultiplied alpha.
        for i in stride(from: 0, to: buffer.count, by: 4) {
            let a = buffer[i + 3]
            guard a > 0, a < 255 else { continue }
            for channel in i..<i + 3 {
                buffer[channel] = UInt8(min(255, Int(buffer[channel]) * 255 / Int(a)))
            }
        }
        return Bitmap(width: width, height: height, rgba: buffer)
    }
    #endif

    #if canImport(AppKit)
    private static func readByAppKit(_ url: URL, wanted size: Int) -> PictureFile? {
        guard let image = NSImage(contentsOf: url), image.size.width > 0 else { return nil }
        let nominal = (width: Int(image.size.width.rounded()), height: Int(image.size.height.rounded()))
        let hasPixels = image.representations.contains { $0 is NSBitmapImageRep }
        let (width, height) = hasPixels ? nominal : (size, size)
        let bitmap = drawn(width: width, height: height) { context in
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            context.setShouldAntialias(!hasPixels)
            context.interpolationQuality = hasPixels ? .none : .high
            image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
            NSGraphicsContext.restoreGraphicsState()
        }
        return bitmap.map { PictureFile(bitmap: $0, nominal: nominal) }
    }
    #endif
}
