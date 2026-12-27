import Foundation

struct OSMBlock {
    var strings = StringPool([])
    var granularity: Int64 = 100
    /// In milliseconds.
    var dateGranularity: Int64 = 1000
    var latOffset: Int64 = 0
    var lonOffset: Int64 = 0

    func text(_ index: Int) -> String { strings.text(index) }

    func seconds(_ raw: Int64) -> Int64 { dateGranularity &* raw / 1000 }

    func latitude(_ raw: Int64) -> Double {
        Self.quantise(latOffset &+ granularity &* raw)
    }

    func longitude(_ raw: Int64) -> Double {
        Self.quantise(lonOffset &+ granularity &* raw)
    }

    /// Towards 0, as in libosmium.
    private static func quantise(_ nanodegrees: Int64) -> Double {
        Double(nanodegrees / 100) * 1e-7
    }
}
