/// 1 code of theirs drawing a meaning: how often, over which zooms, and over how much ground.
struct TheirRung {
    let code: Int
    let look: TheirLook
    let finest: Int
    let coarsest: Int
    var seen: Sighting
}
