import Foundation

enum RecoverPace {
    static let progressStride = 4096
    private static let mostCores = 16

    static var cores: Int { max(1, min(ProcessInfo.processInfo.activeProcessorCount, mostCores)) }
}
