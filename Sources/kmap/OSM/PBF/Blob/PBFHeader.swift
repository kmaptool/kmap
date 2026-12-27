import Foundation

enum PBFHeader {
    static func box(in blob: UnsafeRawBufferPointer) throws -> BBox? {
        try InflatedBlob(blob).withBytes { bytes in
            var block = ProtoReader(bytes)
            while let field = block.nextField() {
                if field.number == PBFSchema.headerBBox { return box(block.lengthDelimited(wire: field.wire)) }
                block.skip(wire: field.wire)
            }
            return nil
        }
    }

    /// Required by the format: a history file would bring back every deleted object.
    static func refuseUnknownFeatures(in blob: UnsafeRawBufferPointer) throws {
        // The data is readable without the header.
        let features = (try? features(PBFSchema.headerRequiredFeature, in: blob)) ?? []
        if let unknown = features.first(where: { !PBFSchema.requiredFeatures.contains($0) }) {
            throw PBFError.unsupportedFeature(unknown)
        }
    }

    /// Whether the ways have the coordinates of their nodes, which may be missing from the file.
    static func hasLocations(in blob: UnsafeRawBufferPointer) -> Bool {
        let features = (try? features(PBFSchema.headerOptionalFeature, in: blob)) ?? []
        return features.contains(PBFSchema.locationsFeature)
    }

    /// Whether the objects are in the order of nodes, ways, relations, each by id.
    static func isSorted(in blob: UnsafeRawBufferPointer) -> Bool {
        let features = (try? features(PBFSchema.headerOptionalFeature, in: blob)) ?? []
        return features.contains(PBFSchema.sortedFeature)
    }

    /// A corner of 0 is written too: mkgmap refuses a box without it.
    static func block(box: BBox?) -> [UInt8] {
        var block = ProtoWriter()
        if let box {
            block.message(PBFSchema.headerBBox) { corners in
                corners.zigzagField(PBFSchema.bboxLeft, nanodegrees(box.minLon))
                corners.zigzagField(PBFSchema.bboxRight, nanodegrees(box.maxLon))
                corners.zigzagField(PBFSchema.bboxTop, nanodegrees(box.maxLat))
                corners.zigzagField(PBFSchema.bboxBottom, nanodegrees(box.minLat))
            }
        }
        for feature in PBFSchema.requiredFeatures { block.stringField(PBFSchema.headerRequiredFeature, feature) }
        block.stringField(PBFSchema.headerWritingProgram, PBFSchema.writingProgram)
        return block.bytes
    }

    private static func features(_ number: Int, in blob: UnsafeRawBufferPointer) throws -> [String] {
        try InflatedBlob(blob).withBytes { bytes in
            var features: [String] = []
            var block = ProtoReader(bytes)
            while let field = block.nextField() {
                if field.number == number, field.wire == Wire.lengthDelimited {
                    features.append(String(decoding: block.lengthDelimited(wire: field.wire), as: UTF8.self))
                } else {
                    block.skip(wire: field.wire)
                }
            }
            return features
        }
    }

    private static func nanodegrees(_ degrees: Double) -> Int64 {
        Int64((degrees * PBFSchema.bboxScale).rounded())
    }

    /// Nil where it is damaged, as for a file without one.
    private static func box(_ bytes: UnsafeRawBufferPointer) -> BBox? {
        var reader = ProtoReader(bytes)
        var box = BBox(minLon: 0, minLat: 0, maxLon: 0, maxLat: 0)
        while let corner = reader.nextField() {
            switch corner.number {
            case PBFSchema.bboxLeft: box.minLon = Double(reader.zigzag(wire: corner.wire)) / PBFSchema.bboxScale
            case PBFSchema.bboxRight: box.maxLon = Double(reader.zigzag(wire: corner.wire)) / PBFSchema.bboxScale
            case PBFSchema.bboxTop: box.maxLat = Double(reader.zigzag(wire: corner.wire)) / PBFSchema.bboxScale
            case PBFSchema.bboxBottom: box.minLat = Double(reader.zigzag(wire: corner.wire)) / PBFSchema.bboxScale
            default: reader.skip(wire: corner.wire)
            }
        }
        return reader.isDamaged ? nil : box
    }
}
