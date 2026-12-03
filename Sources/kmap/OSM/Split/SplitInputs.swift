import Foundation

struct SplitInputs {
    let urls: [URL]
    /// The readers' threads do not see a task's cancellation.
    private let shouldStop: () -> Bool
    private let course: ProgressCourse<Int>

    init(_ urls: [URL], shouldStop: @escaping () -> Bool = { false }) {
        self.urls = urls
        self.shouldStop = shouldStop
        course = ProgressCourse(weights: urls.map { Double(FileTools.size(of: $0)) })
    }

    var count: Int { urls.count }
    var indices: Range<Int> { urls.indices }

    func reader(_ index: Int, reporting report: ProgressReport = .silent) -> PBFReader {
        var reader = PBFReader(url: urls[index], shouldStop: shouldStop)
        reader.progress = report.part(index, of: course)
        return reader
    }

    func stopIfAsked() throws {
        if shouldStop() { throw CancellationError() }
    }
}
