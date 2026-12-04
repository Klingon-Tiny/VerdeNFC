import Foundation

/// The 80-byte (20 page) memory image of a MIFARE Ultralight EV1 tag.
///
/// Layout as used by the Bonaverde Berlin:
/// - pages 0–3   (bytes 0–15):  UID, lock bytes, OTP. These belong to the physical tag.
/// - pages 4–15  (bytes 16–63): recipe data and checksums. The only pages this app writes.
/// - pages 16–19 (bytes 64–79): EV1 configuration. Never written.
struct TagImage: Equatable {
    static let pageCount = 20
    static let byteCount = pageCount * 4
    /// The only pages this app will ever write.
    static let writablePages = 4...15

    var bytes: [UInt8]

    init() {
        bytes = [UInt8](repeating: 0, count: Self.byteCount)
    }

    init(bytes source: [UInt8]) {
        var padded = Array(source.prefix(Self.byteCount))
        if padded.count < Self.byteCount {
            padded += [UInt8](repeating: 0, count: Self.byteCount - padded.count)
        }
        bytes = padded
    }

    /// Loads a built-in profile string (hex, spaces ignored) from byte 16 onwards,
    /// the same way the original app did.
    init(profileData: String) {
        self.init()
        let digits = Array(profileData.filter { !$0.isWhitespace })
        var target = 16
        var position = 0
        while target < Self.byteCount, position + 1 < digits.count {
            guard let value = UInt8(String(digits[position...(position + 1)]), radix: 16) else { break }
            bytes[target] = value
            target += 1
            position += 2
        }
    }

    // MARK: - Pages

    func page(_ index: Int) -> [UInt8] {
        Array(bytes[(index * 4)..<(index * 4 + 4)])
    }

    func pageHex(_ index: Int) -> String {
        page(index).hexString()
    }

    static func pageRole(_ index: Int) -> String {
        switch index {
        case 0...1: return "UID"
        case 2: return "UID · lock"
        case 3: return "OTP"
        case 4...15: return "data"
        default: return "config"
        }
    }

    // MARK: - Fields

    /// True when the image carries a real tag header (read from a tag or a full dump).
    var hasHeader: Bool { !bytes[0..<8].allSatisfy { $0 == 0 } }

    /// True when no recipe data is loaded.
    var isEmpty: Bool { bytes[16..<64].allSatisfy { $0 == 0 } }

    var commandType: UInt8 { bytes[41] }

    var otp: [UInt8] { Array(bytes[12..<16]) }

    /// A tag whose OTP page is all FF has been used up by the machine.
    var isOTPExhausted: Bool { otp.allSatisfy { $0 == 0xFF } }

    /// Data pages (4–15) that the static lock bytes have locked for good.
    var lockedDataPages: [Int] {
        let lock0 = bytes[10]
        let lock1 = bytes[11]
        var pages: [Int] = []
        for page in 4...7 where (lock0 & (1 << UInt8(page))) != 0 {
            pages.append(page)
        }
        for page in 8...15 where (lock1 & (1 << UInt8(page - 8))) != 0 {
            pages.append(page)
        }
        return pages
    }

    /// Minutes between roasting and brewing, big-endian at bytes 48/49.
    var pauseMinutes: Int {
        get { (Int(bytes[48]) << 8) | Int(bytes[49]) }
        set {
            let value = min(max(newValue, 0), 0xFFFF)
            bytes[48] = UInt8(value >> 8)
            bytes[49] = UInt8(value & 0xFF)
        }
    }

    var storedCRC16: UInt16 { UInt16(bytes[46]) | (UInt16(bytes[47]) << 8) }
    var storedCRC8: UInt8 { bytes[60] }
    var computedCRC8: UInt8 { VerdeChecksums.crc8(ofImage: bytes) }
    var crc8IsValid: Bool { storedCRC8 == computedCRC8 }

    /// Which CRC16 variant matches the stored checksum. Only meaningful when the
    /// image contains the header of the tag the checksum was made for.
    var detectedUsage: TagUsage? {
        guard hasHeader else { return nil }
        if VerdeChecksums.crc16(bytes, usage: .multiUse) == storedCRC16 { return .multiUse }
        if VerdeChecksums.crc16(bytes, usage: .singleUse) == storedCRC16 { return .singleUse }
        return nil
    }

    /// Combines this recipe with the header (pages 0–3) of the destination tag and
    /// recomputes both checksums, exactly as the original app did before writing.
    func merged(withDestinationHeader header: [UInt8], usage: TagUsage) -> TagImage {
        var result = self
        let fullHeader = TagImage(bytes: header).bytes[0..<16]
        result.bytes.replaceSubrange(0..<16, with: fullHeader)
        let crc16 = VerdeChecksums.crc16(result.bytes, usage: usage)
        result.bytes[46] = UInt8(crc16 & 0xFF)
        result.bytes[47] = UInt8(crc16 >> 8)
        result.bytes[60] = VerdeChecksums.crc8(ofImage: result.bytes)
        return result
    }

    // MARK: - Dump files

    /// One page per line, 8 hex digits: the format of the original app and Mifare++ Ultra.
    var dumpText: String {
        (0..<Self.pageCount).map { pageHex($0) }.joined(separator: "\n") + "\n"
    }

    /// Parses a dump file. Accepts the simple format (one page of hex per line,
    /// non-hex lines ignored) and Flipper Zero `.nfc` files ("Page 0: 04 6E EB 09").
    static func parseDump(_ text: String) -> TagImage? {
        let lines = text
            .split(whereSeparator: { $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }

        if let flipper = parseFlipper(lines) {
            return flipper
        }

        var collected: [UInt8] = []
        for line in lines where !line.isEmpty && !line.hasPrefix("#") {
            let token = line.prefix { !$0.isWhitespace }
            guard token.count % 2 == 0, token.allSatisfy({ $0.isHexDigit }) else { continue }
            var index = token.startIndex
            while index < token.endIndex, collected.count < byteCount {
                let next = token.index(index, offsetBy: 2)
                guard let value = UInt8(token[index..<next], radix: 16) else { break }
                collected.append(value)
                index = next
            }
        }
        return collected.isEmpty ? nil : TagImage(bytes: collected)
    }

    private static func parseFlipper(_ lines: [String]) -> TagImage? {
        var image = TagImage()
        var found = false
        for line in lines where line.hasPrefix("Page ") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let numberText = line[line.index(line.startIndex, offsetBy: 5)..<colon]
                .trimmingCharacters(in: .whitespaces)
            guard let page = Int(numberText), (0..<pageCount).contains(page) else { continue }
            let tokens = line[line.index(after: colon)...].split(separator: " ")
            for (offset, token) in tokens.prefix(4).enumerated() {
                if let value = UInt8(token, radix: 16) {
                    image.bytes[page * 4 + offset] = value
                }
            }
            found = true
        }
        return found ? image : nil
    }
}

/// Maps the pause slider to minutes: 1-minute steps up to 2 h,
/// 5-minute steps up to 6 h, then 15-minute steps (same scale as the original app).
enum PauseScale {
    static let maxTick = 300

    static func minutes(forTick tick: Int) -> Int {
        if tick < 120 { return tick }
        if tick < 168 { return 120 + 5 * (tick - 120) }
        return 360 + 15 * (tick - 168)
    }

    static func tick(forMinutes minutes: Int) -> Int {
        let tick: Int
        if minutes < 120 {
            tick = minutes
        } else if minutes < 360 {
            tick = (minutes - 120) / 5 + 120
        } else {
            tick = (minutes - 360) / 15 + 168
        }
        return min(max(tick, 0), maxTick)
    }

    static func format(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        if minutes < 1440 { return "\(minutes / 60) h \(minutes % 60) min" }
        return "\(minutes / 1440) d \((minutes % 1440) / 60) h \(minutes % 60) min"
    }
}
