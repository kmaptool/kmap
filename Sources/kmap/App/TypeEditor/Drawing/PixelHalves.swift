import Foundation

/// The day and the night picture of a type.
struct PixelHalves: Equatable {
    var day: XpmBlock
    var night: XpmBlock?
    /// Whether the night has its own pixels, as in some third-party files. Otherwise it has those
    /// of the day.
    let isNightApart: Bool

    init(day: XpmBlock, night: XpmBlock?) {
        self.day = day
        let aligned = night.flatMap { NightPairing.aligned($0, to: day) }
        self.night = aligned ?? night
        isNightApart = night != nil && aligned == nil
    }

    /// With the night redrawn on the current day pixels.
    var joined: PixelHalves {
        guard let night, !isNightApart else { return self }
        var out = self
        out.night = NightPairing.night(night, onTheDrawingOf: day)
        return out
    }

    /// New pixels are clear. Nil where the palette has no room for a clear colour.
    func resized(to size: PixelSize) -> PixelHalves? {
        var out = self
        if isNightApart {
            out.day = day.resized(width: size.width, height: size.height)
            out.night = night?.resized(width: size.width, height: size.height)
        } else {
            let (padded, clearAt) = joined.withClearColour()
            out.day = padded.day.resized(width: size.width, height: size.height, clearAt: clearAt)
            out.night = padded.night.map { NightPairing.night($0, onTheDrawingOf: out.day) }
        }
        let isDone = [out.day, out.night].allSatisfy {
            $0.map { $0.width == size.width && $0.height == size.height } ?? true
        }
        return isDone ? out : nil
    }

    /// New pixels are clear at night too, so the colour must be clear in both halves.
    private func withClearColour() -> (halves: PixelHalves, at: Int?) {
        guard let night else { return (self, nil) }
        if let at = day.palette.indices.first(where: {
            day.palette[$0].colour == nil && night.palette[$0].colour == nil
        }) {
            return (self, at)
        }
        let used = Set(day.palette.map(\.key))
        guard day.palette.count < XpmBlock.mostColours,
            let key = (0...day.palette.count).lazy.map({ XpmKey.key($0, width: max(1, day.charsPerPixel)) })
                .first(where: { !used.contains($0) })
        else { return (self, nil) }
        var out = self
        out.day = day.adding((key: key, colour: nil))
        out.night = night.adding((key: key, colour: nil))
        return (out, day.palette.count)
    }
}
