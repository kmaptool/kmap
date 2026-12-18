enum SetupStage: Equatable {
    case asking
    case installing
    case failed(String)
    case ready
}
