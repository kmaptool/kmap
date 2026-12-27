import Foundation

enum PBFError: Error, CustomStringConvertible, LocalizedError {
    case empty
    case truncated(String)
    case corrupt
    case unreadableBlock
    /// The size of a blob when inflated, in bytes.
    case oversized(Int)
    case unsupportedCompression(String)
    case unsupportedFeature(String)
    case plainNodes
    case removedNodes
    /// The order is not the one that the header states.
    case unsorted

    private static let megabyte = 1 << 20

    var description: String {
        switch self {
        case .empty: return "the file is empty"
        case .truncated(let what): return "the file is incomplete or damaged: it ends in the middle of \(what)"
        case .corrupt: return "the file is damaged: a blob cannot be decompressed"
        case .unreadableBlock: return "the file is damaged: a blob cannot be decoded"
        case .oversized(let bytes):
            let size = (Double(bytes) / Double(Self.megabyte)).rounded(.up)
            return "the file is damaged: a blob size of \(Int(size)) MB is over the format limit of"
                + " \(PBFSchema.maxUncompressedBlob / Self.megabyte) MB"
        case .unsupportedCompression(let how):
            return "the file is compressed with \(how); only zlib is supported; conversion:"
                + " osmium cat in.osm.pbf -o out.osm.pbf -f pbf,pbf_compression=zlib"
        case .plainNodes:
            return "the nodes are stored in the plain layout, not as dense nodes; only dense nodes are supported;"
                + " conversion: osmium cat in.osm.pbf -o out.osm.pbf -f pbf,pbf_dense_nodes=true"
        case .removedNodes:
            return "the untagged nodes of the ways are not in the file, only their coordinates (LocationsOnWays);"
                + " remedy: the original file, or osmium add-locations-to-ways with --keep-untagged-nodes"
        case .unsorted:
            return "the objects are not in the order declared in the file header (Sort.Type_then_ID);"
                + " remedy: osmium sort in.osm.pbf -o out.osm.pbf"
        case .unsupportedFeature(let feature):
            return "the required feature \(feature) is not supported" + Self.meaning(of: feature)
        }
    }

    private static func meaning(of feature: String) -> String {
        switch feature {
        case "HistoricalInformation": " (a history file)"
        case PBFSchema.locationsFeature: " (ways with the coordinates of their nodes)"
        default: ""
        }
    }
}
