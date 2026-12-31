import XCTest

@testable import kmap

/// Draws a screen and sends keys to it. No requests go to the servers of the data packs.
///
/// Every test of a screen is `async`, as the test list on Linux cannot name a synchronous
/// main-actor method.
@MainActor
class ScreenTestCase: XCTestCase {
    lazy var ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil }))

    /// The screen as text, with an open list or question.
    @discardableResult
    func drawn(_ screen: Screen, width: Int = 110, height: Int = 40) -> String {
        surface(of: screen, width: width, height: height).asText()
    }

    func surface(of screen: Screen, width: Int = 110, height: Int = 40) -> Surface {
        let surface = Surface(), rect = Rect(x: 2, y: 2, w: width - 4, h: height - 4)
        surface.resize(width, height)
        surface.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(into: surface, rect: rect, ctx: ctx)
        screen.renderOverlay(into: surface, rect: rect, ctx: ctx)
        return surface
    }

    /// - Returns: the route of the last key.
    @discardableResult
    func press(_ keys: KeyEvent..., on screen: Screen) -> Route {
        var route = Route.none
        for key in keys { route = screen.handle(key, ctx: ctx) }
        return route
    }

    func type(_ text: String, into screen: Screen) {
        for character in text { _ = screen.handle(.char(character), ctx: ctx) }
    }

    /// A folder in place of the settings file, until the end of the test.
    func refuseSettings() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        FileTools.removeIfPresent(file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        addTeardownBlock {
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
    }

    func moveDown(_ screen: Screen, by steps: Int) {
        for _ in 0..<steps { _ = screen.handle(.down, ctx: ctx) }
    }

    func pushed(_ route: Route) -> Screen? {
        if case .push(let screen) = route { return screen }
        return nil
    }

    func offers(_ label: String, _ screen: Screen) -> Bool { screen.footerHints.contains { $0.label == t(label) } }
}
