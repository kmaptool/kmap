import Foundation

extension CLI {
    struct LogPrinter {
        enum Item {
            case heading(String)
            case stage(StageID, StageStatus, detail: String)
            case line(LogEvent)
        }

        /// By number, not place: the log keeps only its last 4000 events.
        private var printedSeq = 0

        mutating func drain(_ log: Log) {
            drain(log.snapshot())
        }

        /// A mark goes above the first line written after its time. Lines past `last` wait.
        mutating func drain(_ lines: [LogEvent], marks: [(at: Date, mark: Item)] = [], through last: Int = .max) {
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

        /// Marks of one time keep their order; one later than every line comes last.
        static func interleaved(_ lines: [LogEvent], marks: [(at: Date, mark: Item)]) -> [Item] {
            var waiting = marks.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
                .map(\.element)[...]
            var out: [Item] = []
            for line in lines {
                while let next = waiting.first, next.at <= line.at {
                    out.append(next.mark)
                    waiting = waiting.dropFirst()
                }
                out.append(.line(line))
            }
            return out + waiting.map(\.mark)
        }

        /// Not drawn on a `Surface`, so the Windows console substitution is made here.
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
    }
}
