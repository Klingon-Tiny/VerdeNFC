import Foundation

#if canImport(CoreNFC)
import CoreNFC

/// Reads and writes MIFARE Ultralight (EV1) tags with Core NFC.
///
/// Safety rules, carried over from the original app and tightened:
/// - only pages 4–15 are ever written; UID, lock bytes, OTP and config pages are never touched
/// - the destination header is read in the same session right before writing
/// - a destination whose OTP is FFFFFFFF, or whose data pages are locked, is refused
/// - every written page is read back and compared
final class UltralightNFC: NSObject, NFCTagReaderSessionDelegate {
    static let shared = UltralightNFC()

    static var isAvailable: Bool { NFCTagReaderSession.readingAvailable }

    private let queue = DispatchQueue(label: "VerdeNFC.nfc")
    private let lock = NSLock()
    private var session: NFCTagReaderSession?
    private var job: NFCJob?
    private var continuation: CheckedContinuation<NFCOutcome, Error>?

    // MARK: - Public API

    @MainActor
    func run(_ job: NFCJob, prompt: String) async throws -> NFCOutcome {
        guard Self.isAvailable else { throw VerdeNFCError.nfcUnavailable }
        return try await withCheckedThrowingContinuation { continuation in
            let created: NFCTagReaderSession? = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: queue)
            guard let session = created else {
                continuation.resume(throwing: VerdeNFCError.nfcUnavailable)
                return
            }
            guard claim(continuation, job: job, session: session) else {
                continuation.resume(throwing: VerdeNFCError.busy)
                return
            }
            session.alertMessage = prompt
            session.begin()
        }
    }

    // MARK: - State (all access goes through the lock)

    private func claim(_ continuation: CheckedContinuation<NFCOutcome, Error>, job: NFCJob, session: NFCTagReaderSession) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard self.continuation == nil else { return false }
        self.continuation = continuation
        self.job = job
        self.session = session
        return true
    }

    private func currentJob() -> NFCJob? {
        lock.lock()
        defer { lock.unlock() }
        return job
    }

    /// Resumes the waiting caller exactly once; later calls are ignored.
    private func finish(_ result: Result<NFCOutcome, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        job = nil
        session = nil
        lock.unlock()
        pending?.resume(with: result)
    }

    private func fail(_ session: NFCTagReaderSession, with error: Error) {
        finish(.failure(error))
        session.invalidate(errorMessage: error.localizedDescription)
    }

    // MARK: - NFCTagReaderSessionDelegate

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        finish(.failure(Self.translate(error)))
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard tags.count == 1, let tag = tags.first else {
            session.alertMessage = "More than one tag found. Present only one tag."
            queue.asyncAfter(deadline: .now() + .milliseconds(500)) {
                session.restartPolling()
            }
            return
        }
        guard case let .miFare(mifare) = tag else {
            fail(session, with: VerdeNFCError.notMiFare)
            return
        }
        guard let job = currentJob() else {
            session.invalidate()
            return
        }

        Task {
            do {
                try await session.connect(to: tag)
                guard mifare.mifareFamily == .ultralight else { throw VerdeNFCError.notUltralight }

                let outcome: NFCOutcome
                switch job {
                case .read:
                    outcome = try await Self.read(mifare)
                case let .write(image, usage):
                    outcome = try await Self.write(image, usage: usage, to: mifare)
                }

                session.alertMessage = Self.successMessage(for: outcome)
                finish(.success(outcome))
                session.invalidate()
            } catch {
                fail(session, with: Self.translate(error))
            }
        }
    }

    // MARK: - Tag operations

    private static func read(_ tag: any NFCMiFareTag) async throws -> NFCOutcome {
        var bytes = [UInt8](repeating: 0, count: TagImage.byteCount)
        for start in stride(from: 0, to: 16, by: 4) {
            let chunk = try await readFourPages(tag, from: start)
            bytes.replaceSubrange((start * 4)..<(start * 4 + 16), with: chunk)
        }
        // Optional extras, done last because a NAK can reset a non-EV1 tag.
        let version = await getVersion(tag)
        if let config = try? await readFourPages(tag, from: 16) {
            bytes.replaceSubrange(64..<80, with: config)
        }
        let info = TagInfo(uid: [UInt8](tag.identifier), version: version)
        return .read(TagImage(bytes: bytes), info)
    }

    private static func write(_ source: TagImage, usage: TagUsage, to tag: any NFCMiFareTag) async throws -> NFCOutcome {
        // 1. The destination's own header: UID, lock bytes, OTP.
        let header = try await readFourPages(tag, from: 0)
        let destination = TagImage(bytes: header)
        if destination.isOTPExhausted {
            throw VerdeNFCError.otpExhausted
        }
        let locked = destination.lockedDataPages
        if !locked.isEmpty {
            throw VerdeNFCError.pagesLocked(locked)
        }

        // 2. Recipe + destination header + fresh checksums.
        let merged = source.merged(withDestinationHeader: header, usage: usage)

        // 3. Write the data pages, and only those.
        for page in TagImage.writablePages {
            try await writePage(page, data: merged.page(page), to: tag)
        }

        // 4. Read everything back and compare.
        var mismatched: [Int] = []
        for start in stride(from: 4, to: 16, by: 4) {
            let chunk = try await readFourPages(tag, from: start)
            for offset in 0..<4 where Array(chunk[(offset * 4)..<(offset * 4 + 4)]) != merged.page(start + offset) {
                mismatched.append(start + offset)
            }
        }
        if !mismatched.isEmpty {
            throw VerdeNFCError.verifyFailed(mismatched)
        }

        let version = await getVersion(tag)
        let info = TagInfo(uid: [UInt8](tag.identifier), version: version)
        return .written(merged, info)
    }

    /// READ (0x30) returns 16 bytes: four pages starting at `page`.
    private static func readFourPages(_ tag: any NFCMiFareTag, from page: Int) async throws -> [UInt8] {
        let response = try await tag.sendMiFareCommand(commandPacket: Data([0x30, UInt8(page)]))
        guard response.count == 16 else { throw VerdeNFCError.readFailed(page: page) }
        return [UInt8](response)
    }

    /// WRITE (0xA2) one page. The tag answers with a 4-bit ACK (0xA) or NAK.
    private static func writePage(_ page: Int, data: [UInt8], to tag: any NFCMiFareTag) async throws {
        guard TagImage.writablePages.contains(page), data.count == 4 else {
            throw VerdeNFCError.invalidPage(page)
        }
        let response = try await tag.sendMiFareCommand(commandPacket: Data([0xA2, UInt8(page)] + data))
        if response.count == 1, let ack = response.first, (ack & 0x0F) != 0x0A {
            throw VerdeNFCError.writeRejected(page: page, response: ack)
        }
    }

    /// GET_VERSION (0x60): 8 bytes on EV1 and NTAG chips, nothing on older Ultralights.
    private static func getVersion(_ tag: any NFCMiFareTag) async -> [UInt8]? {
        guard let response = try? await tag.sendMiFareCommand(commandPacket: Data([0x60])),
              response.count == 8 else { return nil }
        return [UInt8](response)
    }

    // MARK: - Helpers

    private static func translate(_ error: Error) -> Error {
        guard let readerError = error as? NFCReaderError else { return error }
        switch readerError.code {
        case .readerSessionInvalidationErrorUserCanceled:
            return VerdeNFCError.cancelled
        case .readerSessionInvalidationErrorSessionTimeout:
            return VerdeNFCError.timeout
        default:
            return readerError
        }
    }

    private static func successMessage(for outcome: NFCOutcome) -> String {
        switch outcome {
        case .read: return "Tag read."
        case .written: return "Tag written and verified."
        }
    }
}

#else

/// Fallback for SDKs without Core NFC, so the project still builds there.
final class UltralightNFC {
    static let shared = UltralightNFC()
    static var isAvailable: Bool { false }

    @MainActor
    func run(_ job: NFCJob, prompt: String) async throws -> NFCOutcome {
        throw VerdeNFCError.nfcUnavailable
    }
}

#endif
