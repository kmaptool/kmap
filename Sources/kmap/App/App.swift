import Foundation

/// The terminal and the render loop, on the main actor.
@MainActor
final class App {
    /// A held arrow repeats faster than the frames: with 1 key per frame the list would move on
    /// after the release.
    private static let keysPerFrame = 32
    /// Nothing is drawn on a smaller terminal.
    private static let leastSize = (w: 20, h: 6)

    private let terminal = Terminal()
    private let surface = Surface()
    private let ctx = AppContext()
    private var stack = ScreenStack(root: MainMenuScreen())
    private var lastFrame = ""
    private var lastSize = (w: 0, h: 0)

    func run() async {
        Paths.bootstrap()
        if let error = ctx.settings.unopened {
            CLILog.error(SettingsFile.notOpened(error))
            exit(CLIExit.failed)
        }
        L10n.bootstrap(ctx.settings)
        terminal.start()
        defer { terminal.stop() }

        ctx.regions.loadIfNeeded()
        ctx.patch.renewIfStale()

        while !stack.hasQuit {
            takeKeys()
            let screen = stack.active
            terminal.setMouseTracking(screen.wantsMouse)
            screen.tick(ctx)

            let (w, h) = terminal.size()
            surface.resize(w, h)
            render(screen, width: w, height: h)
            ctx.frame += 1

            if terminal.inputHasEnded { exitWithoutATerminal() }
            // The wait for a key sets the pace of the loop. The yield is for background work.
            await Task.yield()
        }
    }

    /// Up to `keysPerFrame` decoded keys. A change of screen ends the run, so that the new screen
    /// is drawn.
    private func takeKeys() {
        guard let key = terminal.readKey() else { return }
        let screen = stack.active
        stack.apply(screen.handle(key, ctx: ctx), ctx)
        var taken = 1
        while taken < Self.keysPerFrame, !stack.hasQuit, stack.active === screen,
            terminal.hasBufferedKey, let more = terminal.readKey()
        {
            stack.apply(screen.handle(more, ctx: ctx), ctx)
            taken += 1
        }
    }

    /// Without input the loop would not wait.
    private func exitWithoutATerminal() -> Never {
        terminal.stop()
        CLILog.error(
            "kmap's interface needs a terminal to read keys from. Run"
                + " it from one, or use the command line — `kmap --help`"
                + " lists what it can do without a screen."
        )
        ProgramEnd.clear()
        exit(1)
    }

    private func render(_ screen: Screen, width: Int, height: Int) {
        guard width > Self.leastSize.w, height > Self.leastSize.h else { return }
        // A file dialog moves the console, so an unchanged frame is drawn again too.
        if terminal.takeRepaintRequest() { lastFrame = "" }
        // The terminal rewraps the old frame at a resize.
        if (width, height) != lastSize {
            lastSize = (width, height)
            lastFrame = ""
            terminal.clearScreen()
        }
        surface.clear(ctx.theme.base)

        ctx.machine.refresh(at: ctx.frame)
        HeaderBar(surface: surface, theme: ctx.theme).draw(title: screen.title, load: ctx.machine.load, width: width)
        let inset = Chrome.inset
        let content = Rect(x: inset, y: inset, w: width - 2 * inset, h: height - 2 * inset)
        screen.render(into: surface, rect: content, ctx: ctx)
        FooterBar(surface: surface, theme: ctx.theme).draw(screen.footerHints, width: width, y: height - 1)
        screen.renderOverlay(into: surface, rect: content, ctx: ctx)

        let frame = surface.compose()
        guard frame != lastFrame else { return }
        terminal.output(frame)
        lastFrame = frame
    }
}
