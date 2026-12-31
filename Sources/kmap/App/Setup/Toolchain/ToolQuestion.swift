enum ToolQuestion: Equatable {
    case installAsRoot(ToolID)
    case remove(ToolID)

    var tool: ToolID {
        switch self {
        case .installAsRoot(let id), .remove(let id): id
        }
    }
}
