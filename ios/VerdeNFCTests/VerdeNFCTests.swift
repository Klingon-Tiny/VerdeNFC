import XCTest
@testable import VerdeNFC

/// Logic tests. The reference vector is the real "filterreset" tag from the original README.
final class VerdeNFCTests: XCTestCase {
    private static let readmeDump = """
    046EEB09
    4ACF5980
    5C480000
    FFFFFFFF
    AA96644B
    05AA9641
    3278AAAC
    5F5005AA
    B8414696
    376E5A2D
    230F0F00
    0601FAF8
    00000000
    00000000
    00000000
    18000000
    000000FF
    00050000
    00000000
    00000000
    """

    private func readmeImage() throws -> TagImage {
        try XCTUnwrap(TagImage.parseDump(Self.readmeDump))
    }

    // MARK: - Checksums

    func testReadmeTagChecksumsMatchSingleUse() throws {
        let image = try readmeImage()
        XCTAssertEqual(image.storedCRC16, 0xF8FA)
        XCTAssertEqual(VerdeChecksums.crc16(image.bytes, usage: .singleUse), 0xF8FA)
        XCTAssertEqual(VerdeChecksums.crc16(image.bytes, usage: .multiUse), 0x12E8)
        XCTAssertEqual(VerdeChecksums.crc8(ofImage: image.bytes), 0x18)
        XCTAssertTrue(image.crc8IsValid)
        XCTAssertEqual(image.detectedUsage, .singleUse)
    }

    func testMergeRebuildsTheOriginalTag() throws {
        let original = try readmeImage()
        var recipeOnly = original
        for index in 0..<16 { recipeOnly.bytes[index] = 0 }
        recipeOnly.bytes[46] = 0
        recipeOnly.bytes[47] = 0
        recipeOnly.bytes[60] = 0

        let merged = recipeOnly.merged(withDestinationHeader: original.page(0) + original.page(1) + original.page(2) + original.page(3),
                                       usage: .singleUse)
        XCTAssertEqual(Array(merged.bytes[0..<64]), Array(original.bytes[0..<64]))
    }

    func testMergeWithMultiUseWritesMultiUseChecksum() throws {
        let original = try readmeImage()
        let merged = original.merged(withDestinationHeader: Array(original.bytes[0..<16]), usage: .multiUse)
        XCTAssertEqual(merged.storedCRC16, 0x12E8)
        XCTAssertEqual(merged.detectedUsage, .multiUse)
        XCTAssertTrue(merged.crc8IsValid)
    }

    // MARK: - Profiles

    func testEveryProfileHolds34Bytes() {
        for profile in ProfileLibrary.all {
            let digits = profile.data.filter { !$0.isWhitespace }
            XCTAssertEqual(digits.count, 68, profile.name)
            XCTAssertTrue(digits.allSatisfy { $0.isHexDigit }, profile.name)
        }
    }

    func testProfileIDsAreUnique() {
        let ids = ProfileLibrary.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testProfileLoadsFromByte16() throws {
        let profile = try XCTUnwrap(ProfileLibrary.profile(id: 1))
        let image = TagImage(profileData: profile.data)
        XCTAssertTrue(image.bytes[0..<16].allSatisfy { $0 == 0 })
        XCTAssertEqual(image.bytes[16], 0xAA)
        XCTAssertEqual(image.bytes[17], 0xA0)
        XCTAssertEqual(image.commandType, 0x01)
        XCTAssertEqual(image.bytes[46], 0x89)
        XCTAssertEqual(image.bytes[47], 0x1A)
        XCTAssertEqual(image.pauseMinutes, 0)
        XCTAssertFalse(image.isEmpty)
        XCTAssertNil(image.detectedUsage, "Profiles carry no header, so usage can't be detected")
    }

    func testNightRoastHasTenHourPause() throws {
        let profile = try XCTUnwrap(ProfileLibrary.profile(id: 12))
        XCTAssertEqual(TagImage(profileData: profile.data).pauseMinutes, 600)
    }

    // MARK: - Pause slider

    func testPauseScaleRoundTrips() {
        for tick in 0...PauseScale.maxTick {
            XCTAssertEqual(PauseScale.tick(forMinutes: PauseScale.minutes(forTick: tick)), tick)
        }
        XCTAssertEqual(PauseScale.minutes(forTick: 184), 600)
        XCTAssertEqual(PauseScale.format(minutes: 600), "10 h 0 min")
    }

    // MARK: - Dump files

    func testDumpTextRoundTrips() throws {
        let image = try readmeImage()
        XCTAssertEqual(TagImage.parseDump(image.dumpText), image)
    }

    func testSimpleParserSkipsNonHexLines() throws {
        let expected = try readmeImage()
        let image = try XCTUnwrap(TagImage.parseDump("filterreset\n" + Self.readmeDump))
        XCTAssertEqual(image, expected)
    }

    func testFlipperFormat() throws {
        let flipper = """
        Filetype: Flipper NFC device
        Device type: Mifare Ultralight EV1
        UID: 04 6E EB 4A CF 59 80
        Pages total: 20
        Page 0: 04 6E EB 09
        Page 1: 4A CF 59 80
        Page 10: 23 0F 0F 00
        Page 11: 06 01 FA F8
        """
        let image = try XCTUnwrap(TagImage.parseDump(flipper))
        XCTAssertEqual(image.page(0), [0x04, 0x6E, 0xEB, 0x09])
        XCTAssertEqual(image.page(1), [0x4A, 0xCF, 0x59, 0x80])
        XCTAssertEqual(image.commandType, 0x0F)
        XCTAssertEqual(image.storedCRC16, 0xF8FA)
    }

    // MARK: - Safety checks

    func testOTPAndLockDetection() throws {
        let image = try readmeImage()
        XCTAssertTrue(image.isOTPExhausted)
        XCTAssertEqual(image.lockedDataPages, [])

        var locked = TagImage()
        locked.bytes[10] = 0b0001_0000   // L4
        locked.bytes[11] = 0b1000_0001   // L8 and L15
        XCTAssertEqual(locked.lockedDataPages, [4, 8, 15])
        XCTAssertFalse(locked.isOTPExhausted)
    }

    func testDecoderNamesTheCommand() throws {
        let image = try readmeImage()
        let sections = TagDecoder.sections(for: image, tagInfo: nil)
        let command = try XCTUnwrap(sections.first { $0.title == "Command" })
        XCTAssertEqual(command.rows.first?.value, "0x0F · reset filter counter")
    }
}
