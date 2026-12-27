/// The keys that decide the kind of the way a barrier is on.
enum BarrierWayKey {
    case highway, barrier

    static let names = KnownWords<BarrierWayKey>([("highway", .highway), ("barrier", .barrier)])
}
