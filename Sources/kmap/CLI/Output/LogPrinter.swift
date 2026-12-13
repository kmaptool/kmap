import Foundation

struct LogPrinter {
    /// A number, not a place: the log drops its oldest events.
    private var printedSeq = 0

    static func printIfVerbose(_ log: Log) {
        guard CLIOutput.showing == .debug else { return }
        var printer = LogPrinter()
        printer.drain(log)
    }

    /// A mark precedes the first line written after its time; equal marks keep their order.
    static func interleaved(_ lines: [LogEvent], marks: [(at: Date, mark: LogPrinterItem)]) -> [LogPrinterItem] {
        var waiting = marks.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
            .map(\.element)[...]
        var out: [LogPrinterItem] = []
        for line in lines {
            while let next = waiting.first, next.at <= line.at {
                out.append(next.mark)
                waiting = waiting.dropFirst()
            }
            out.append(.line(line))
        }
        return out + waiting.map(\.mark)
    }

    static func prefix(_ event: LogEvent) -> String {
        switch event.kind {
        case .step: return "> "
        case .ok: return "\(Glyph.drawable("✓")) "
        case .plain, .output:
            switch event.severity {
            case .warn: return "! "
            case .error: return "\(Glyph.drawable("✕")) "
            case .debug, .info: return "  "
            }
        }
    }

    mutating func drain(_ log: Log) {
        drain(log.snapshot())
    }

    mutating func drain(
        _ lines: [LogEvent],
        marks: [(at: Date, mark: LogPrinterItem)] = [],
        through last: Int = .max
    ) {
        let fresh = lines.filter { $0.seq > printedSeq && $0.seq <= last }
        for item in Self.interleaved(fresh, marks: marks) {
            switch item {
            case .heading(let text):
                CLILog.line(text)
            case .stage(let stage, let status, let detail):
                CLIOutput.stage(stage.rawValue, status.rawValue, title: stage.title, detail: detail)
            case .line(let line):
                CLILog.line(Self.prefix(line) + line.text)
                CLIOutput.log(line)
            }
        }
        printedSeq = fresh.reduce(printedSeq) { max($0, $1.seq) }
    }
}
