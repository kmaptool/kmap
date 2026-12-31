import Foundation

/// The scroll position in the log of a build.
struct BuildLog {
    private(set) var showsDetail = false
    /// Lines back from the last one.
    private(set) var scroll = 0
    /// The last line of the previous frame.
    private var newest: Int?

    mutating func toggleDetail() { showsDetail.toggle() }

    /// - Parameter lines: positive is back.
    mutating func move(by lines: Int) { scroll = max(0, scroll + lines) }

    mutating func goToStart() { scroll = .max / 2 }

    mutating func goToEnd() { scroll = 0 }

    /// New lines do not move those on screen, unless the last one is visible.
    mutating func lines(of log: Log, height: Int) -> [LogEvent] {
        let lines = log.snapshot().filter { showsDetail || $0.severity > .debug }
        scroll = Widgets.logScroll(scroll, holding: lines, after: newest)
        scroll = Widgets.logScroll(scroll, lines: lines.count, height: height)
        newest = lines.last?.seq
        return lines
    }
}
