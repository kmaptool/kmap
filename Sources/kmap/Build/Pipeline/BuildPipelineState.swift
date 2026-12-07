import Foundation

struct BuildPipelineState {
    var task: Task<Void, Never>?
    var startedAt = Date()
    var finishedAt: Date?
    var finished = false
    var failure: String?
    var outputs: [BuildOutput] = []
}
