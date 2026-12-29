/// Resamples a picture to another size.
///
/// An axis that shrinks is averaged by area, and one that grows is bilinear. The colours are
/// premultiplied for the filter, so that transparent pixels do not tint the edges.
enum Resampling {
    /// 4 channels per pixel, premultiplied. Float, as a sum of many samples would overflow a byte.
    private typealias Grid = (width: Int, height: Int, values: [Float])

    static func resampled(_ source: Bitmap, toSquare size: Int) -> Bitmap {
        resampled(source, width: size, height: size)
    }

    static func resampled(_ source: Bitmap, width: Int, height: Int) -> Bitmap {
        guard !source.isEmpty, width > 0, height > 0 else { return Bitmap(width: 0, height: 0) }
        if source.width == width && source.height == height { return source }

        // The shrinking axis goes first. At a scale of 1 both filters are exact.
        let shrunk = areaAverage(
            premultiplied(source),
            width: min(width, source.width),
            height: min(height, source.height)
        )
        let grown =
            shrunk.width == width && shrunk.height == height ? shrunk : bilinear(shrunk, width: width, height: height)
        return straight(grown)
    }

    private static func premultiplied(_ source: Bitmap) -> Grid {
        var values = [Float](repeating: 0, count: source.width * source.height * 4)
        for i in stride(from: 0, to: values.count, by: 4) {
            let alpha = Float(source.rgba[i + 3]) / 255
            for channel in i..<i + 3 { values[channel] = Float(source.rgba[channel]) * alpha }
            values[i + 3] = Float(source.rgba[i + 3])
        }
        return (source.width, source.height, values)
    }

    private static func straight(_ grid: Grid) -> Bitmap {
        var out = Bitmap(width: grid.width, height: grid.height)
        for i in stride(from: 0, to: grid.values.count, by: 4) {
            let alpha = grid.values[i + 3]
            let scale = alpha > 0 ? 255 / alpha : 0
            for channel in i..<i + 3 { out.rgba[channel] = clamped(grid.values[channel] * scale) }
            out.rgba[i + 3] = clamped(alpha)
        }
        return out
    }

    /// Each pixel is the mean of the part of the source it covers.
    private static func areaAverage(_ source: Grid, width dw: Int, height dh: Int) -> Grid {
        let (sw, sh) = (source.width, source.height)
        if sw == dw, sh == dh { return source }
        var out = [Float](repeating: 0, count: dw * dh * 4)
        let xScale = Float(sw) / Float(dw)
        let yScale = Float(sh) / Float(dh)

        for dy in 0..<dh {
            let top = Float(dy) * yScale
            let bottom = min(Float(dy + 1) * yScale, Float(sh))
            let firstRow = Int(top)
            let lastRow = min(Int(bottom.rounded(.up)) - 1, sh - 1)

            for dx in 0..<dw {
                let left = Float(dx) * xScale
                let right = min(Float(dx + 1) * xScale, Float(sw))
                let firstColumn = Int(left)
                let lastColumn = min(Int(right.rounded(.up)) - 1, sw - 1)

                var sums: (Float, Float, Float, Float) = (0, 0, 0, 0)
                var weight: Float = 0
                for sy in firstRow...max(firstRow, lastRow) {
                    // The part of the row inside the pixel.
                    let rowWeight = min(bottom, Float(sy + 1)) - max(top, Float(sy))
                    guard rowWeight > 0 else { continue }
                    for sx in firstColumn...max(firstColumn, lastColumn) {
                        let columnWeight = min(right, Float(sx + 1)) - max(left, Float(sx))
                        guard columnWeight > 0 else { continue }
                        let w = rowWeight * columnWeight
                        let i = (sy * sw + sx) * 4
                        sums.0 += source.values[i] * w
                        sums.1 += source.values[i + 1] * w
                        sums.2 += source.values[i + 2] * w
                        sums.3 += source.values[i + 3] * w
                        weight += w
                    }
                }
                let j = (dy * dw + dx) * 4
                guard weight > 0 else { continue }
                out[j] = sums.0 / weight
                out[j + 1] = sums.1 / weight
                out[j + 2] = sums.2 / weight
                out[j + 3] = sums.3 / weight
            }
        }
        return (dw, dh, out)
    }

    /// Each pixel is interpolated between the 4 of the source around it.
    private static func bilinear(_ source: Grid, width dw: Int, height dh: Int) -> Grid {
        let (sw, sh) = (source.width, source.height)
        var out = [Float](repeating: 0, count: dw * dh * 4)
        // By the centres of the pixels, so that the corners stay in place.
        let xScale = Float(sw) / Float(dw)
        let yScale = Float(sh) / Float(dh)

        for dy in 0..<dh {
            let sourceY = max(0, (Float(dy) + 0.5) * yScale - 0.5)
            let y0 = min(Int(sourceY), sh - 1)
            let y1 = min(y0 + 1, sh - 1)
            let fy = sourceY - Float(y0)

            for dx in 0..<dw {
                let sourceX = max(0, (Float(dx) + 0.5) * xScale - 0.5)
                let x0 = min(Int(sourceX), sw - 1)
                let x1 = min(x0 + 1, sw - 1)
                let fx = sourceX - Float(x0)

                let j = (dy * dw + dx) * 4
                for channel in 0..<4 {
                    let topLeft = source.values[(y0 * sw + x0) * 4 + channel]
                    let topRight = source.values[(y0 * sw + x1) * 4 + channel]
                    let bottomLeft = source.values[(y1 * sw + x0) * 4 + channel]
                    let bottomRight = source.values[(y1 * sw + x1) * 4 + channel]
                    let top = topLeft + (topRight - topLeft) * fx
                    let bottom = bottomLeft + (bottomRight - bottomLeft) * fx
                    out[j + channel] = top + (bottom - top) * fy
                }
            }
        }
        return (dw, dh, out)
    }

    private static func clamped(_ value: Float) -> UInt8 {
        UInt8(max(0, min(255, value.rounded())))
    }
}
