/// The kinds of sample read.
enum TIFFSample {
    case uint16
    case int16
    case uint32
    case int32
    case float32

    init?(bits: Int, format: TIFFSampleFormat) {
        switch (bits, format) {
        case (16, .unsigned): self = .uint16
        case (16, .signed): self = .int16
        case (32, .unsigned): self = .uint32
        case (32, .signed): self = .int32
        case (32, .float): self = .float32
        default: return nil
        }
    }

    var size: Int {
        switch self {
        case .uint16, .int16: 2
        case .uint32, .int32, .float32: 4
        }
    }
}
