enum BoxData {
    static func of(_ box: BBox) -> JSONValue {
        [
            "minLat": .double(box.minLat), "minLon": .double(box.minLon),
            "maxLat": .double(box.maxLat), "maxLon": .double(box.maxLon)
        ]
    }
}
