import Foundation

/// An archive of files stored as they are.
enum ZipFixture {
    /// - Parameter broken: a file whose checksum is wrong.
    static func archive(_ files: [(name: String, data: Data)], broken: String? = nil) -> Data {
        var body = Data(), directory = Data()
        for file in files {
            let checksum = file.name == broken ? 0 : crc(file.data), at = body.count
            var facts = little(10, 2)
            facts += little(0, 2) + little(0, 2)
            facts += little(0, 2) + little(0x21, 2)
            facts += little(checksum, 4)
            facts += little(UInt32(file.data.count), 4) + little(UInt32(file.data.count), 4)
            facts += little(UInt32(file.name.utf8.count), 2) + little(0, 2)
            body += little(0x0403_4b50, 4) + facts
            body += Data(file.name.utf8) + file.data
            directory += little(0x0201_4b50, 4) + little(20, 2)
            directory += facts + little(0, 2)
            directory += little(0, 2) + little(0, 2)
            directory += little(0, 4) + little(UInt32(at), 4)
            directory += Data(file.name.utf8)
        }
        var end = little(0x0605_4b50, 4) + little(0, 4)
        end += little(UInt32(files.count), 2) + little(UInt32(files.count), 2)
        end += little(UInt32(directory.count), 4) + little(UInt32(body.count), 4)
        end += little(0, 2)
        return body + directory + end
    }

    /// A whole archive of `bytes`.
    static func whole(bytes: Int) -> Data {
        archive([("x", Data(count: bytes - archive([("x", Data())]).count))])
    }

    private static func little(_ value: UInt32, _ size: Int) -> Data {
        Data((0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * UInt32($0))) })
    }

    private static func crc(_ data: Data) -> UInt32 {
        let polynomial: UInt32 = 0xEDB8_8320
        let table = (0..<256).map { byte in
            var value = UInt32(byte)
            for _ in 0..<8 { value = value & 1 == 1 ? polynomial ^ (value >> 1) : value >> 1 }
            return value
        }
        var value = ~UInt32(0)
        data.withUnsafeBytes { bytes in
            for byte in bytes {
                let slot = Int(UInt8(truncatingIfNeeded: value) ^ byte)
                value = table[slot] ^ (value >> 8)
            }
        }
        return ~value
    }
}
