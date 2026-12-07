import Foundation

struct DEMTileShare {
    var unconverted: [(lat: Int, lon: Int)] = []
    var missing: [(lat: Int, lon: Int)] = []
    var asked: [(lat: Int, lon: Int)] = []
    var unpublished = 0
    var listed = false
}
