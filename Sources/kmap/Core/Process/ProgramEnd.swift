import Foundation

/// Nothing started outlives the program, and no file is left unfinished.
enum ProgramEnd {
    static func clear(grace: TimeInterval = RunningTools.exitGrace) {
        RunningTools.shared.leave(grace: grace)
        UnfinishedFiles.shared.removeAll()
    }
}
