import Foundation

/// A Garmin Custom POI file (`.gpi`). A POI of an `.img` has no field for a description; one here
/// has, and a device shows it with all its lines. The file is a tree of records:
///
///     0   the format, the time and the name of the file
///     1   the kind of the file and the code page of its texts
///     9   the category that a device has the points under
///       8   a group, with the box of its points
///         2   a point: its place and name
///           4   the number of its bitmap, if there is one
///          10   its description
///     5   the bitmap
struct GPIFile {
    /// The start of 1990.
    static let epoch = Date(timeIntervalSince1970: 631_065_600)

    /// Of the size of a picture and its colours.
    private static let bitmapHeader = 36

    let points: [GPIPoint]
    /// In the code page.
    let category: [UInt8]
    let codePage: Int
    /// In the file, not on the disk.
    let name: String
    /// Without one the points are in the list of the device and not on the map.
    var icon: GPIIcon?
    var madeAt = Date()

    var data: Data {
        // The end is a tag without a meaning and a size of 0.
        header + kind + categoryRecord + Data([0xff, 0xff, 0, 0, 0, 0, 0, 0])
    }

    private var header: Data {
        // Clamped to 32 bits: a wrong clock or `SOURCE_DATE_EPOCH` must not stop the file.
        let seconds = madeAt.timeIntervalSince(Self.epoch)
        let name = GPIText(codePage: CodePage.utf8).bytes(of: name)
        var out = Data("GRMREC00".utf8)
        out += GPIRecord.u32(seconds.isFinite ? UInt32(min(max(0, seconds), Double(UInt32.max))) : 0)
        out += GPIRecord.u16(0)
        out += GPIRecord.u16(UInt16(name.count))
        return GPIRecord.bytes(0, out + name)
    }

    private var kind: Data {
        var out = Data("POI".utf8) + Data([0, 0, 0]) + Data("00".utf8)
        out += GPIRecord.u16(UInt16(truncatingIfNeeded: codePage))
        out += GPIRecord.u16(0)
        return GPIRecord.bytes(1, out)
    }

    private var categoryRecord: Data {
        let groups = GPIGroup.groups(of: GPIPoint.sorted(points))
        // The groups count as its own part, the bitmap does not.
        let own = groups.reduce(into: GPIRecord.text(category)) { $0 += $1.record(isDrawn: icon != nil) }
        return GPIRecord.bytes(9, own, records: icon.map { GPIRecord.bytes(5, bitmap($0)) } ?? Data())
    }

    private func bitmap(_ icon: GPIIcon) -> Data {
        let imageBytes = icon.width * icon.height
        // From the start of the record.
        let imageStart = GPIRecord.headerSize + Self.bitmapHeader
        var out = GPIRecord.u16(0)
        out += GPIRecord.u16(UInt16(icon.width))
        out += GPIRecord.u16(UInt16(icon.height))
        // The bytes of a row and the bits of a pixel.
        out += GPIRecord.u16(UInt16(icon.width))
        out += GPIRecord.u16(8)
        out += GPIRecord.u16(0)
        out += GPIRecord.u32(UInt32(imageBytes))
        out += GPIRecord.u32(UInt32(imageStart))
        out += GPIRecord.u32(UInt32(icon.palette.count))
        out += GPIRecord.u32(icon.transparent)
        out += GPIRecord.u32(1)
        out += GPIRecord.u32(UInt32(imageStart + imageBytes))
        let missing = max(0, imageBytes - icon.pixels.count)
        out += Data(icon.pixels.prefix(imageBytes)) + Data(count: missing)
        for colour in icon.palette { out += Data([colour.blue, colour.green, colour.red, 0]) }
        return out
    }
}
