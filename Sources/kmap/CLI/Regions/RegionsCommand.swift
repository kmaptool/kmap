import Foundation

struct RegionsCommand: CLICommand {
    let arguments: [String]

    func run() async -> Int32 {
        // No region's name starts with a dash.
        if let flag = arguments.first(where: { $0.hasPrefix("-") }) {
            return CLIOutput.refuse("unknown option for kmap regions: \(flag)")
        }
        let index = RegionIndex()
        do {
            try await index.load()
        } catch {
            if Task.isCancelled { return CLIOutput.cancelled() }
            return CLIOutput.failure(ErrorWords.of(error))
        }
        return RegionAnswer(query: arguments.joined(separator: " "), index: index).give()
    }
}
