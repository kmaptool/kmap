import Foundation

struct OutputPlacement: BuildStep {
    let context: BuildContext

    /// All or none, or a receiver shows parts of 2 maps.
    func place(_ outputs: [(source: URL, destination: URL)]) throws -> [BuildOutput] {
        var staged: [(source: URL, partial: URL, moved: Bool)] = []
        // A moved partial is the only copy of the new map.
        func unstage() {
            for item in staged {
                guard item.moved else {
                    FileTools.removeIfPresent(item.partial)
                    continue
                }
                if (try? FileTools.move(item.partial, to: item.source)) == nil, FileTools.exists(item.partial) {
                    log.warn("the new map stays in \(Paths.display(item.partial))")
                }
            }
        }
        for output in outputs {
            let partial = Self.partial(of: output.destination)
            FileTools.removeIfPresent(partial)
            do {
                try FileTools.move(output.source, to: partial)
                staged.append((output.source, partial, true))
            } catch {
                FileTools.removeIfPresent(partial)
                do {
                    try FileTools.copy(output.source, to: partial)
                    staged.append((output.source, partial, false))
                } catch {
                    FileTools.removeIfPresent(partial)
                    unstage()
                    throw error
                }
            }
        }
        // A BaseCamp folder held open stays whole.
        do {
            try FileTools.replace(zip(outputs, staged).map { ($0.destination, $1.partial) })
        } catch {
            unstage()
            throw error
        }
        return outputs.map { output in
            let destination = output.destination
            let size = FileTools.treeSize(of: destination)
            log.ok("→ \(Paths.display(destination))  \(Fmt.bytes(size))")
            return BuildOutput(name: destination.lastPathComponent, url: destination, size: size)
        }
    }

    private static func partial(of output: URL) -> URL {
        output.deletingLastPathComponent().appendingPathComponent(output.lastPathComponent + ".partial")
    }
}
