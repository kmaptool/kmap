/// An area that gets a POI from mkgmap.
struct VenueArea {
    typealias Ring = [(x: Double, y: Double)]

    let id: VenueID
    /// The place in the file, to order areas of equal size: the sort is not stable.
    let seen: Int
    let venue: Venue
    let contact: VenueContact
    let box: (x0: Double, y0: Double, x1: Double, y1: Double)
    let size: Double
    /// With those of the holes.
    private let rings: [Ring]

    /// Nil for less than a triangle.
    init?(id: VenueID, seen: Int, venue: Venue, contact: VenueContact = VenueContact(), rings: [Ring]) {
        let rings = rings.filter { $0.count >= RingAssembly.fewestNodes }, nodes = rings.joined()
        let xs = nodes.lazy.map(\.x), ys = nodes.lazy.map(\.y)
        guard let x0 = xs.min(), let y0 = ys.min(), let x1 = xs.max(), let y1 = ys.max() else { return nil }
        self.id = id
        self.seen = seen
        self.venue = venue
        self.contact = contact
        self.rings = rings
        box = (x0, y0, x1, y1)
        size = (x1 - x0) * (y1 - y0)
    }

    /// The longer side of the box.
    var extent: Double { max(box.x1 - box.x0, box.y1 - box.y0) }

    /// By ray casting, after the box.
    func contains(_ point: (x: Double, y: Double)) -> Bool {
        guard point.x >= box.x0, point.x <= box.x1, point.y >= box.y0, point.y <= box.y1 else { return false }
        var within = false
        for ring in rings {
            var j = ring.count - 1
            for i in 0..<ring.count {
                if (ring[i].y > point.y) != (ring[j].y > point.y) {
                    let across =
                        (ring[j].x - ring[i].x) * (point.y - ring[i].y)
                        / (ring[j].y - ring[i].y) + ring[i].x
                    if point.x < across { within.toggle() }
                }
                j = i
            }
        }
        return within
    }

    /// Whether the box of the other is in this one, and its centre on this ground.
    func encloses(_ inner: VenueArea) -> Bool {
        guard inner.box.x0 >= box.x0, inner.box.y0 >= box.y0, inner.box.x1 <= box.x1, inner.box.y1 <= box.y1
        else { return false }
        return contains(((inner.box.x0 + inner.box.x1) / 2, (inner.box.y0 + inner.box.y1) / 2))
    }
}
