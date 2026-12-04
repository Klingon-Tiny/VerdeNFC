import Foundation

struct DecodedRow: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

struct DecodedSection: Identifiable {
    let title: String
    let rows: [DecodedRow]
    var id: String { title }
}

/// Human-readable view of a tag image. Field meanings follow the community
/// reverse-engineering behind the original app's "Adv" tab.
enum TagDecoder {
    static func commandName(_ type: UInt8) -> String {
        switch type {
        case 0x01: return "roast, grind and brew"
        case 0x02: return "roast"
        case 0x04: return "grind"
        case 0x05: return "grind and brew"
        case 0x06: return "brew"
        case 0x0F: return "reset filter counter"
        case 0x11: return "set filter usage to 30 (request filter)"
        case 0x12: return "clean grinder with special cleaning beans"
        case 0x13: return "maintenance (descale brewing system)"
        default: return "unknown"
        }
    }

    static func sections(for image: TagImage, tagInfo: TagInfo?) -> [DecodedSection] {
        let b = image.bytes
        let type = image.commandType
        var sections: [DecodedSection] = []

        sections.append(DecodedSection(title: "Tag header", rows: [
            DecodedRow(label: "UID", value: b[0..<9].hexString()),
            DecodedRow(label: "Internal · lock", value: b[9..<12].hexString()),
            DecodedRow(label: "OTP", value: b[12..<16].hexString() + (image.isOTPExhausted ? " (used up)" : "")),
        ]))

        var recipe: [DecodedRow] = []
        if [0x01, 0x02, 0x03].contains(type) {
            recipe.append(DecodedRow(label: "Rec1", value: "Temp1 \(2 * Int(b[16]))° · Temp2 \(b[17])° · Pmax \(b[18])% · P \(b[19])%"))
            recipe.append(DecodedRow(label: "Rec2", value: "Temp1 \(2 * Int(b[21]))° · Temp2 \(b[22])° · Pmax \(b[23])% · P \(b[24])% · \(5 * Int(b[25])) s"))
            recipe.append(DecodedRow(label: "Rec3", value: "Temp1 \(2 * Int(b[26]))° · Temp2 \(b[27])° · Pmax \(b[28])% · P \(b[29])%"))
            recipe.append(DecodedRow(label: "Rec4", value: "Temp1 \(2 * Int(b[31]))° · Temp2 \(b[32])° · Pmax \(b[33])% · P \(b[34])% · \(5 * Int(b[35])) s"))
        }
        if [0x04, 0x05, 0x12].contains(type) {
            recipe.append(DecodedRow(label: "Rec5", value: "Temp2 \(b[37])° · Pmax \(b[38])% · Grind \(b[39]) s"))
        } else {
            recipe.append(DecodedRow(label: "Rec5", value: "Temp2 \(b[37])° · Pmax \(b[38])%"))
        }
        sections.append(DecodedSection(title: "Recipe", rows: recipe))

        var command = [
            DecodedRow(label: "Type", value: "0x" + String(format: "%02X", type) + " · " + commandName(type)),
            DecodedRow(label: "Time_Stat_7", value: "\(b[42]) min"),
        ]
        if type == 0x01 || type == 0x03 {
            command.append(DecodedRow(label: "Pause", value: PauseScale.format(minutes: image.pauseMinutes)))
        }
        sections.append(DecodedSection(title: "Command", rows: command))

        var checks = [DecodedRow(label: "CRC16 stored", value: b[46..<48].hexString())]
        if image.hasHeader {
            let single = VerdeChecksums.crc16(b, usage: .singleUse)
            let multi = VerdeChecksums.crc16(b, usage: .multiUse)
            checks.append(DecodedRow(label: "CRC16 single-use", value: [UInt8(single & 0xFF), UInt8(single >> 8)].hexString()))
            checks.append(DecodedRow(label: "CRC16 multi-use", value: [UInt8(multi & 0xFF), UInt8(multi >> 8)].hexString()))
            checks.append(DecodedRow(label: "CRC16 verdict", value: image.detectedUsage.map { "valid \($0.rawValue) tag" } ?? "no match"))
            checks.append(DecodedRow(label: "CRC8", value: "stored " + String(format: "%02X", image.storedCRC8)
                + " · computed " + String(format: "%02X", image.computedCRC8)))
        } else {
            checks.append(DecodedRow(label: "Note", value: "Recomputed with the destination tag's UID when writing"))
        }
        sections.append(DecodedSection(title: "Checksums", rows: checks))

        if let info = tagInfo {
            sections.append(DecodedSection(title: "Last scanned tag", rows: [
                DecodedRow(label: "UID", value: info.uidHex),
                DecodedRow(label: "Chip", value: info.chipName),
            ]))
        }
        return sections
    }
}
