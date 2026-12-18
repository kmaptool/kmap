import Foundation

struct OutputPlacement: BuildStep {
    /// Where `moved`, the partial is the only copy.
    private typealias Staged = (source: URL, partial: URL, moved: Bool)

    let context: BuildContext
    var unfinished = UnfinishedFiles.shared
    var isSameDisk: @Sendable (URL, URL) -> Bool = { FileTools.sameVolume($0, $1) }

    /// All or none, or a receiver shows parts of 2 maps.
    func place(_ outputs: [(source: URL, destination: URL)]) throws -> [BuildOutput] {
        var staged: [Staged] = []
        do {
            for output in outputs { staged.append(try stage(output.source, for: output.destination)) }
            for item in staged where !item.moved {
                guard unfinished.forget(item.partial) else { throw CancellationError() }
            }
            // A BaseCamp folder held open stays whole.
            try FileTools.replace(zip(outputs, staged).map { ($0.destination, $1.partial) })
        } catch {
            for item in staged { unstage(item) }
            throw error
        }
        for item in staged where !item.moved { FileTools.removeIfPresent(item.source) }
        return outputs.map { output in
            let destination = output.destination
            let size = FileTools.treeSize(of: destination)
            log.ok("→ \(Paths.display(destination))  \(Fmt.bytes(size))")
            return BuildOutput(name: destination.lastPathComponent, url: destination, size: size)
        }
    }

    private func stage(_ source: URL, for destination: URL) throws -> Staged {
        let folder = destination.deletingLastPathComponent()
        let partial = folder.appendingPathComponent(destination.lastPathComponent + ".partial")
        FileTools.removeIfPresent(partial)
        if isSameDisk(source, folder) {
            if (try? FileTools.move(source, to: partial)) != nil { return (source, partial, true) }
            FileTools.removeIfPresent(partial)
        }
        // To another disk it takes a while, and is of no use unfinished.
        guard unfinished.add(partial) else { throw CancellationError() }
        do {
            try FileTools.copy(source, to: partial)
        } catch {
            unstage((source, partial, false))
            throw error
        }
        return (source, partial, false)
    }

    private func unstage(_ item: Staged) {
        guard item.moved else {
            FileTools.removeIfPresent(item.partial)
            unfinished.forget(item.partial)
            return
        }
        if (try? FileTools.move(item.partial, to: item.source)) == nil, FileTools.exists(item.partial) {
            log.warn("the new map stays in \(Paths.display(item.partial))")
        }
    }
}
