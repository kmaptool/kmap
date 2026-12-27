import Foundation

/// Puts the shapes of the ways on the ground. The cut of an extract runs through ways, so some
/// points have no node.
struct RoadPlacement {
    private enum Step: Hashable, Sendable {
        case roads, obstacles
    }

    let shapes: RoadShapes
    let nodes: RoadNodes
    var progress = ProgressReport.silent

    func network() -> RoadNetwork {
        var network = RoadNetwork()
        network.vocabulary = shapes.network.vocabulary
        network.passages = shapes.network.passages
        network.routeOutlines = shapes.network.routeOutlines
        network.followerStart = shapes.network.followerStart
        network.followerRefs = shapes.network.followerRefs
        network.noExit = nodes.noExit
        network.gates = nodes.gates
        network.barriers = nodes.barriers
        network.freeID = nodes.freeID
        let course = ProgressCourse<Step>([
            (.roads, Double(shapes.network.refs.count)), (.obstacles, Double(shapes.obstacleRefs.count))
        ])
        let cut = LongitudeCut(of: nodes.places)
        network.cut = cut
        placeWays(into: &network, from: cut, progress: progress.part(.roads, of: course))
        placeObstacles(into: &network, from: cut, progress: progress.part(.obstacles, of: course))
        return network
    }

    private func placeWays(into network: inout RoadNetwork, from cut: LongitudeCut, progress: ProgressReport) {
        network.wayID.reserveCapacity(shapes.network.wayCount)
        // For all the points, cut to those kept at the end.
        let count = shapes.network.refs.count
        var refs = [Int64](repeating: 0, count: count)
        var lat = [Double](repeating: 0, count: count)
        var lon = [Double](repeating: 0, count: count)
        let runs = RunCompaction(refs: shapes.network.refs, runs: shapes.network.start, places: nodes.places, cut: cut)
        let points = refs.withUnsafeMutableBufferPointer { refs in
            lat.withUnsafeMutableBufferPointer { lat in
                lon.withUnsafeMutableBufferPointer { lon in
                    runs.write(to: KeptPoints(lat: lat, lon: lon, refs: refs), progress: progress) { way, end in
                        network.wayID.append(shapes.network.wayID[way])
                        if way >= shapes.network.roadCount { network.routeCount += 1 }
                        network.level.append(shapes.network.level[way])
                        network.isPlain.append(shapes.network.isPlain[way])
                        network.start.append(Int32(end))
                    }
                }
            }
        }
        refs.removeLast(count - points)
        lat.removeLast(count - points)
        lon.removeLast(count - points)
        network.refs = refs
        network.lat = lat
        network.lon = lon
    }

    private func placeObstacles(into network: inout RoadNetwork, from cut: LongitudeCut, progress: ProgressReport) {
        let count = shapes.obstacleRefs.count
        var lat = [Double](repeating: 0, count: count)
        var lon = [Double](repeating: 0, count: count)
        let runs = RunCompaction(
            refs: shapes.obstacleRefs,
            runs: shapes.network.obstacleStart,
            places: nodes.places,
            cut: cut
        )
        let points = lat.withUnsafeMutableBufferPointer { lat in
            lon.withUnsafeMutableBufferPointer { lon in
                runs.write(to: KeptPoints(lat: lat, lon: lon), progress: progress) { obstacle, end in
                    network.obstacleKind.append(shapes.network.obstacleKind[obstacle])
                    network.obstacleWord.append(shapes.network.obstacleWord[obstacle])
                    network.obstacleHeight.append(shapes.network.obstacleHeight[obstacle])
                    network.obstacleLevel.append(shapes.network.obstacleLevel[obstacle])
                    network.obstacleStart.append(Int32(end))
                }
            }
        }
        lat.removeLast(count - points)
        lon.removeLast(count - points)
        network.obstacleLat = lat
        network.obstacleLon = lon
    }
}
