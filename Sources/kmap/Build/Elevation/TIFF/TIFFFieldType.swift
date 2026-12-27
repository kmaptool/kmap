enum TIFFFieldType: Int {
    case byte = 1
    case text = 2
    case short = 3
    case long = 4
    case rational = 5
    case signedByte = 6
    case undefined = 7
    case signedShort = 8
    case signedLong = 9
    case signedRational = 10
    case float = 11
    case double = 12
    case directory = 13
    case long8 = 16
    case signedLong8 = 17
    case directory8 = 18

    /// Whether the values are numbers that `TIFFOrder` reads.
    var isNumber: Bool {
        switch self {
        case .byte, .short, .long, .long8, .float, .double: true
        default: false
        }
    }

    /// Bytes per value.
    var size: Int {
        switch self {
        case .byte, .text, .signedByte, .undefined: 1
        case .short, .signedShort: 2
        case .long, .signedLong, .float, .directory: 4
        case .rational, .signedRational, .double, .long8, .signedLong8, .directory8: 8
        }
    }

    func isRead(as tag: TIFFTag) -> Bool { tag == .gdalNodata ? self == .text : isNumber }
}
