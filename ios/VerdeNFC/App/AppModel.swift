import Foundation
import SwiftUI

struct StatusMessage: Equatable {
    enum Kind {
        case info, success, warning, error
    }

    let kind: Kind
    let text: String

    static func info(_ text: String) -> StatusMessage { StatusMessage(kind: .info, text: text) }
    static func success(_ text: String) -> StatusMessage { StatusMessage(kind: .success, text: text) }
    static func warning(_ text: String) -> StatusMessage { StatusMessage(kind: .warning, text: text) }
    static func error(_ text: String) -> StatusMessage { StatusMessage(kind: .error, text: text) }

    var symbol: String {
        switch kind {
        case .info: return "info.circle"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    var tint: Color {
        switch kind {
        case .info: return .secondary
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    enum Source: Equatable {
        case none
        case profile(Int)
        case file(String)
        case tag(String)
    }

    enum Activity: Equatable {
        case reading, writing
    }

    @Published private(set) var image = TagImage()
    @Published private(set) var source: Source = .none
    @Published var usage: TagUsage = .multiUse
    @Published private(set) var pauseTick = 0
    @Published private(set) var activity: Activity?
    @Published var status: StatusMessage?
    @Published private(set) var lastTagInfo: TagInfo?

    var nfcAvailable: Bool { UltralightNFC.isAvailable }

    /// The pause only matters for full roast-grind-brew recipes (type 0x01).
    var pauseEnabled: Bool { image.commandType == 0x01 }

    var canWrite: Bool { nfcAvailable && activity == nil && !image.isEmpty }

    var selectedProfileID: Int? {
        if case let .profile(id) = source { return id }
        return nil
    }

    var sourceSummary: String? {
        switch source {
        case .none, .profile: return nil
        case let .file(name): return "File " + name
        case let .tag(uid): return "Tag " + uid
        }
    }

    var exportFilename: String {
        switch source {
        case .none:
            return "verde-tag"
        case let .profile(id):
            return "verde-" + (ProfileLibrary.profile(id: id)?.slug ?? "profile")
        case let .file(name):
            return (name as NSString).deletingPathExtension + "-copy"
        case let .tag(uid):
            return "verde-tag-" + uid.replacingOccurrences(of: ":", with: "")
        }
    }

    // MARK: - Choosing source data

    func selectProfile(id: Int?) {
        guard let id, let profile = ProfileLibrary.profile(id: id) else { return }
        load(TagImage(profileData: profile.data), source: .profile(id))
        status = .info("Loaded \u{201C}\(profile.name)\u{201D}. Write it to a blank tag when ready.")
    }

    func importDump(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let data = try Data(contentsOf: url)
            let text = String(decoding: data, as: UTF8.self)
            guard let parsed = TagImage.parseDump(text), !parsed.isEmpty else {
                status = .error("No tag data found in \(url.lastPathComponent).")
                return
            }
            load(parsed, source: .file(url.lastPathComponent))
            status = .success("Imported \(url.lastPathComponent)." + usageNote(for: parsed))
        } catch {
            status = .error("Could not open the file: \(error.localizedDescription)")
        }
    }

    func setPauseTick(_ tick: Int) {
        pauseTick = min(max(tick, 0), PauseScale.maxTick)
        image.pauseMinutes = PauseScale.minutes(forTick: pauseTick)
    }

    // MARK: - NFC

    func readTag() async {
        guard activity == nil else { return }
        activity = .reading
        defer { activity = nil }
        do {
            let outcome = try await UltralightNFC.shared.run(.read, prompt: "Hold the SOURCE tag to the top of your iPhone.")
            guard case let .read(tagImage, info) = outcome else { return }
            lastTagInfo = info
            load(tagImage, source: .tag(info.uidHex))
            if tagImage.isEmpty {
                status = .warning("Tag \(info.uidHex) holds no recipe data, so there is nothing to copy.")
            } else {
                status = .success("Read tag \(info.uidHex) (\(info.chipName))." + usageNote(for: tagImage))
            }
        } catch VerdeNFCError.cancelled {
            status = nil
        } catch {
            status = .error(error.localizedDescription)
        }
    }

    func writeTag() async {
        guard activity == nil, !image.isEmpty else { return }
        activity = .writing
        defer { activity = nil }
        do {
            let outcome = try await UltralightNFC.shared.run(
                .write(image, usage: usage),
                prompt: "Hold the BLANK destination tag to the top of your iPhone."
            )
            guard case let .written(written, info) = outcome else { return }
            image = written
            lastTagInfo = info
            if info.isUltralightEV1 {
                status = .success("Written and verified: \(info.uidHex) as a \(usage.rawValue) tag.")
            } else {
                status = .warning("Written and verified, but the chip is \(info.chipName). The Berlin expects MIFARE Ultralight EV1 tags and may reject it.")
            }
        } catch VerdeNFCError.cancelled {
            status = nil
        } catch {
            status = .error(error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private func load(_ newImage: TagImage, source newSource: Source) {
        image = newImage
        source = newSource
        pauseTick = PauseScale.tick(forMinutes: newImage.pauseMinutes)
        if let detected = newImage.detectedUsage {
            usage = detected
        }
    }

    private func usageNote(for image: TagImage) -> String {
        guard let detected = image.detectedUsage else { return "" }
        return " Its checksum matches a \(detected.rawValue) tag, so usage is set to match."
    }
}
