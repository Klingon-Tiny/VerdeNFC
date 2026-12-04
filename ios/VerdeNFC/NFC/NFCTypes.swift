import Foundation

enum NFCJob {
    case read
    case write(TagImage, usage: TagUsage)
}

enum NFCOutcome {
    case read(TagImage, TagInfo)
    case written(TagImage, TagInfo)
}

/// What we learned about the physical tag during a scan.
struct TagInfo: Equatable {
    var uid: [UInt8]
    /// Raw GET_VERSION reply (8 bytes), nil if the tag did not answer.
    var version: [UInt8]?

    var uidHex: String { uid.hexString(separator: ":") }

    var isUltralightEV1: Bool {
        guard let version, version.count >= 7 else { return false }
        return version[2] == 0x03 && (version[6] == 0x0B || version[6] == 0x0E)
    }

    var chipName: String {
        guard let version, version.count >= 7 else { return "no GET_VERSION reply (not an EV1?)" }
        switch (version[2], version[6]) {
        case (0x03, 0x0B): return "MIFARE Ultralight EV1 (MF0UL11)"
        case (0x03, 0x0E): return "MIFARE Ultralight EV1 (MF0UL21)"
        case (0x03, _): return "MIFARE Ultralight family"
        case (0x04, 0x0F): return "NTAG213"
        case (0x04, 0x11): return "NTAG215"
        case (0x04, 0x13): return "NTAG216"
        case (0x04, _): return "NTAG family"
        default: return "unknown chip (" + version.hexString() + ")"
        }
    }
}

enum VerdeNFCError: LocalizedError {
    case nfcUnavailable
    case busy
    case cancelled
    case timeout
    case notMiFare
    case notUltralight
    case readFailed(page: Int)
    case writeRejected(page: Int, response: UInt8)
    case otpExhausted
    case pagesLocked([Int])
    case verifyFailed([Int])
    case invalidPage(Int)

    var errorDescription: String? {
        switch self {
        case .nfcUnavailable:
            return "NFC is not available on this device."
        case .busy:
            return "An NFC scan is already running."
        case .cancelled:
            return "Cancelled."
        case .timeout:
            return "No tag was found before the scan timed out."
        case .notMiFare:
            return "That is not a MIFARE tag."
        case .notUltralight:
            return "That tag is not a MIFARE Ultralight tag."
        case .readFailed(let page):
            return "Reading page \(page) failed. Hold the tag still and try again."
        case .writeRejected(let page, let response):
            return "The tag refused the write to page \(page) (NAK " + String(format: "0x%02X", response) + ")."
        case .otpExhausted:
            return "This tag is used up (OTP is FFFFFFFF). Use a fresh tag."
        case .pagesLocked(let pages):
            return "Pages " + pages.map { String($0) }.joined(separator: ", ") + " are permanently locked on this tag."
        case .verifyFailed(let pages):
            return "The write could not be verified (pages " + pages.map { String($0) }.joined(separator: ", ") + " differ). The tag may be faulty."
        case .invalidPage(let page):
            return "Refusing to write page \(page)."
        }
    }
}
