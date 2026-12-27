/// The places where ways meet on the ground and not in the extract, but for the loose ends.
struct OnePlace {
    var doubled: [DoubledNode] = []
    /// Those of a road on the line of another way, and those of another route on a road.
    var touching: [NearNode] = []
    /// Those without a node.
    var crossings: [RoadCrossing] = []
    /// Those of a road that stops just past the other. The repair of its end may join them.
    var crossingsAtEnds: [RoadCrossing] = []

    var allCrossings: [RoadCrossing] { crossings + crossingsAtEnds }
}
