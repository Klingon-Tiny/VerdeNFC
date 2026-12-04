import Foundation

/// Whether the Berlin treats a tag as single-use or multi-use.
/// The two kinds use different CRC16 variants.
enum TagUsage: String, CaseIterable, Hashable {
    case multiUse = "multi-use"
    case singleUse = "single-use"
}

/// Checksums used on Bonaverde Berlin tags, as reverse-engineered by the
/// community (Hackaverde, Craig Whyte, Michael Grundler) and implemented in
/// the original VerdeNFC by Bernd Trappe.
enum VerdeChecksums {
    // The first two entries are multiplied together; the rest are XOR-ed in.
    private static let singleUseTable: [Int] = [
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x10, 0x12, 0x13, 0x16, 0x17,
        0x19, 0x1B, 0x1C, 0x1F, 0x20, 0x22, 0x25, 0x27, 0x28, 0x29, 0x2A, 0x2D,
    ]
    private static let multiUseTable: [Int] = [
        0x00, 0x02, 0x03, 0x04, 0x06, 0x10, 0x11, 0x12, 0x14, 0x17, 0x18, 0x19,
        0x1B, 0x1E, 0x1F, 0x20, 0x21, 0x23, 0x24, 0x26, 0x28, 0x2A, 0x2B, 0x2C, 0x2D,
    ]

    /// CRC16 stored little-endian at bytes 46/47. It depends on UID bytes,
    /// so it has to be recomputed for every destination tag.
    static func crc16(_ bytes: [UInt8], usage: TagUsage) -> UInt16 {
        let table = usage == .singleUse ? singleUseTable : multiUseTable
        let xorOut: UInt16 = usage == .singleUse ? 0xA1 : 0xD2
        var checksum = UInt16((Int(bytes[table[0]]) * Int(bytes[table[1]]) * 5) & 0xFFFF)
        for index in table.dropFirst(2) {
            checksum ^= UInt16(bytes[index])
        }
        return checksum ^ xorOut
    }

    private static let crc8Table: [UInt8] = (0..<256).map { (index: Int) -> UInt8 in
        var value = index
        for _ in 0..<8 {
            value = (value & 0x80) != 0 ? (value << 1) ^ 0x07 : (value << 1)
        }
        return UInt8(value & 0xFF)
    }

    /// Plain CRC-8, polynomial 0x07, initial value 0.
    static func crc8(_ data: [UInt8]) -> UInt8 {
        var crc: UInt8 = 0
        for byte in data {
            crc = crc8Table[Int(crc ^ byte)]
        }
        return crc
    }

    /// CRC8 stored at byte 60. It covers bytes 0–11 and 16–59.
    static func crc8(ofImage bytes: [UInt8]) -> UInt8 {
        crc8(Array(bytes[0..<12]) + Array(bytes[16..<60]))
    }
}

extension Sequence where Element == UInt8 {
    /// Upper-case hex, e.g. "046EEB09", or "04:6E:EB" with a separator.
    func hexString(separator: String = "") -> String {
        map { String(format: "%02X", $0) }.joined(separator: separator)
    }
}
