import Foundation

struct FolderInTheWay: LocalizedError {
    let folder: URL

    var errorDescription: String? { t("%@ is a folder — name a file in it", PathText.display(folder)) }
}
