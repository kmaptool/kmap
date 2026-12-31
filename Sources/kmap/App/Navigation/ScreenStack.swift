/// The open screens. The first one stays: only `quit` closes the program.
@MainActor
struct ScreenStack {
    private(set) var hasQuit = false
    private var screens: [Screen]

    init(root: Screen) { screens = [root] }

    var active: Screen { screens[screens.count - 1] }

    mutating func apply(_ route: Route, _ ctx: AppContext) {
        switch route {
        case .none: break
        case .push(let screen): screens.append(screen)
        case .pop: if screens.count > 1 { screens.removeLast() }
        case .popToRoot: screens.removeSubrange(1...)
        case .replace(let screen): screens[screens.count - 1] = screen
        case .quit: quit(ctx)
        }
    }

    /// A screen that refuses becomes the active one.
    private mutating func quit(_ ctx: AppContext) {
        if let refusing = screens.dropLast().lastIndex(where: { !$0.mayQuit(ctx) }) {
            screens.removeSubrange((refusing + 1)...)
        } else {
            hasQuit = true
        }
    }
}
