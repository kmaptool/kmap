import Foundation

enum PBFSchema {
    static let blobHeaderKind = 1, blobHeaderSize = 3
    static let blobRaw = 1, blobRawSize = 2, blobDeflated = 3
    static let blobLzma = 4, blobBzip2 = 5, blobLz4 = 6, blobZstd = 7
    static let stringTable = 1, primitiveGroup = 2
    static let granularity = 17, dateGranularity = 18, latOffset = 19, lonOffset = 20
    static let headerBBox = 1, headerRequiredFeature = 4, headerOptionalFeature = 5, headerWritingProgram = 16
    static let bboxLeft = 1, bboxRight = 2, bboxTop = 3, bboxBottom = 4
    static let groupNodes = 1, groupDense = 2, groupWays = 3, groupRelations = 4
    static let denseID = 1, denseInfo = 5, denseLat = 8, denseLon = 9, denseKeysVals = 10
    static let elementID = 1, elementKeys = 2, elementVals = 3, elementInfo = 4
    static let infoDate = 2
    static let wayRefs = 8
    static let memberRoles = 8, memberIDs = 9, memberKinds = 10
    static let stringEntry = 1

    static let headerBlob = "OSMHeader", dataBlob = "OSMData"
    static let requiredFeatures = ["OsmSchema-V0.6", "DenseNodes"]
    static let locationsFeature = "LocationsOnWays"
    static let sortedFeature = "Sort.Type_then_ID"
    static let writingProgram = "kmap"

    /// In front of every blob header, big-endian.
    static let lengthPrefix = MemoryLayout<UInt32>.size
    static let maxUncompressedBlob = 32 << 20
    /// As the format recommends.
    static let usualUncompressedBlob = 16 << 20

    /// To nanodegrees.
    static let bboxScale = 1e9
    /// To the default granularity.
    static let coordinateScale = 1e7
}
