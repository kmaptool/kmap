import Foundation

enum RoadNetworkTrouble: Error, CustomStringConvertible, LocalizedError {
    case tooLarge

    var description: String {
        "the extract holds more road and obstacle points than the repair can number"
            + " -- build it without --repair-ends, or in parts"
    }

    var errorDescription: String? { description }
}
