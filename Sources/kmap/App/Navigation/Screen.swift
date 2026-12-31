import Foundation

/// A view of the whole terminal.
@MainActor
protocol Screen: AnyObject {
    var page: Page { get }
    /// Mouse reporting turns off the text selection of the terminal.
    var wantsMouse: Bool { get }

    /// Every frame, before `render`.
    func tick(_ ctx: AppContext)
    func render(into surface: Surface, rect: Rect, ctx: AppContext)
    /// Drawn over everything: an open list, a dialog.
    func renderOverlay(into surface: Surface, rect: Rect, ctx: AppContext)
    func handle(_ key: KeyEvent, ctx: AppContext) -> Route
    /// Saves the work of a screen under the active one before the program quits.
    /// - Returns: false to stay, with the reason on the screen.
    func mayQuit(_ ctx: AppContext) -> Bool
}

extension Screen {
    var title: String { page.title }
    var footerHints: [Hint] { page.keys }
    var wantsMouse: Bool { false }

    func tick(_ ctx: AppContext) {}
    func mayQuit(_ ctx: AppContext) -> Bool { true }
    func renderOverlay(into surface: Surface, rect: Rect, ctx: AppContext) {}
}
