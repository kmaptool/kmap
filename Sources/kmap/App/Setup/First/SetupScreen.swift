import Foundation

/// Offers to install the tools that a build needs.
final class SetupScreen: Screen {
    let missing: [ToolStatus]
    let installs: SetupInstalls

    private let whenReady: (AppContext) -> Route
    private var asking: Dialog?

    init(
        missing: [ToolStatus],
        installer: InstallAction? = nil,
        recheck: @escaping SetupInstalls.Recheck = { ToolStatus.missing(in: $0.status()) },
        whenReady: @escaping (AppContext) -> Route
    ) {
        self.missing = missing
        self.whenReady = whenReady
        installs = SetupInstalls(installer: installer, recheck: recheck)
        asking = Dialog(
            title: t("some tools are not installed yet"),
            body: [Self.explanation],
            detail: missing.map { (label: $0.name, value: $0.note ?? t("kmap can install this")) },
            confirm: t("install"),
            cancel: t("not now"),
            tone: .plain
        )
    }

    static var explanation: String {
        t(
            "A map is compiled by mkgmap, which is a Java program, so both have to be on"
                + " this machine. kmap fetches them into %@ and changes nothing else.",
            PathText.display(Paths.root)
        )
    }

    var page: Page { Page(t("setup"), subject: subject, keys: keys) }

    private var subject: String {
        switch installs.stage {
        case .asking: return t("%d to install", missing.count)
        case .installing: return installs.progress.tool
        case .failed: return t("did not finish")
        case .ready: return t("ready")
        }
    }

    private var keys: [Hint] {
        switch installs.stage {
        case .asking: return asking?.footerHints ?? []
        case .installing: return [Hint(key: "^C", label: t("stop"))]
        case .failed: return [Hint(key: Glyph.enter, label: t("try again")), Hint(key: "esc", label: t("back"))]
        case .ready: return [Hint(key: Glyph.enter, label: t("build"))]
        }
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        SetupView(screen: self, ctx: ctx).draw(into: s, rect: rect)
        asking?.render(into: s, rect: rect, theme: ctx.theme)
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        switch installs.stage {
        case .asking:
            switch asking.take(key) {
            case .confirmed: installs.start(ctx)
            case .cancelled, nil: return .pop
            case .some(.none): break
            }
        case .installing:
            if key == .ctrl("c") { installs.stop() }
        case .failed:
            switch key {
            case .enter: installs.start(ctx)
            case .esc: return .pop
            case .ctrl("c"): return .quit
            default: break
            }
        case .ready:
            switch key {
            case .enter: return whenReady(ctx)
            case .esc: return .pop
            case .ctrl("c"): return .quit
            default: break
            }
        }
        return .none
    }
}
