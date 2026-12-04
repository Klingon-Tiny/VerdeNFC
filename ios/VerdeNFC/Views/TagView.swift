import SwiftUI
import UniformTypeIdentifiers

/// Main screen: pick source data, choose usage and pause, write a tag.
struct TagView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingImporter = false
    @State private var showingExporter = false

    var body: some View {
        NavigationStack {
            Form {
                sourceSection
                usageSection
                if model.pauseEnabled {
                    pauseSection
                }
                writeSection
                if let status = model.status {
                    Section {
                        Label(status.text, systemImage: status.symbol)
                            .foregroundStyle(status.tint)
                    }
                }
                creditsSection
            }
            .navigationTitle("VerdeNFC")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingExporter = true
                    } label: {
                        Label("Export dump", systemImage: "square.and.arrow.up")
                    }
                    .disabled(model.image.isEmpty)
                }
            }
            // Importer and exporter sit on different views: attaching both to the
            // same view makes one of them silently stop working on some iOS versions.
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.plainText, .data]) { result in
                switch result {
                case let .success(url):
                    model.importDump(from: url)
                case let .failure(error):
                    model.status = .error(error.localizedDescription)
                }
            }
        }
        .fileExporter(
            isPresented: $showingExporter,
            document: TagDumpDocument(text: model.image.dumpText),
            contentType: .plainText,
            defaultFilename: model.exportFilename
        ) { result in
            switch result {
            case let .success(url):
                model.status = .success("Saved \(url.lastPathComponent).")
            case let .failure(error):
                model.status = .error(error.localizedDescription)
            }
        }
    }

    // MARK: - Sections

    private var profileSelection: Binding<Int?> {
        Binding(
            get: { model.selectedProfileID },
            set: { model.selectProfile(id: $0) }
        )
    }

    private var pauseSelection: Binding<Double> {
        Binding(
            get: { Double(model.pauseTick) },
            set: { model.setPauseTick(Int($0.rounded())) }
        )
    }

    private var sourceSection: some View {
        Section {
            Picker("Built-in profile", selection: profileSelection) {
                Text("None").tag(Int?.none)
                ForEach(ProfileLibrary.groups) { group in
                    Section {
                        ForEach(group.profiles) { profile in
                            Text(profile.name).tag(Int?.some(profile.id))
                        }
                    } header: {
                        Text(group.title)
                    }
                }
            }
            .pickerStyle(.navigationLink)

            Button {
                showingImporter = true
            } label: {
                Label("Import a dump file", systemImage: "doc.badge.plus")
            }

            Button {
                Task { await model.readTag() }
            } label: {
                Label(model.activity == .reading ? "Reading…" : "Read a source tag", systemImage: "wave.3.right")
            }
            .disabled(!model.nfcAvailable || model.activity != nil)

            if let summary = model.sourceSummary {
                LabeledContent("Loaded", value: summary)
            }
        } header: {
            Text("1. Choose source data")
        } footer: {
            if !model.nfcAvailable {
                Text("This device can't read NFC tags. You can still browse profiles and import or export dumps.")
            }
        }
    }

    private var usageSection: some View {
        Section {
            Picker("Usage", selection: $model.usage) {
                Text("Multi-use").tag(TagUsage.multiUse)
                Text("Single-use").tag(TagUsage.singleUse)
            }
            .pickerStyle(.segmented)
        } header: {
            Text("2. Choose usage type")
        } footer: {
            Text("Picks which checksum variant is written. Reading a tag or importing a full dump sets this for you when its checksum matches.")
        }
    }

    private var pauseSection: some View {
        Section {
            Slider(value: pauseSelection, in: 0...Double(PauseScale.maxTick), step: 1)
            LabeledContent("Pause", value: PauseScale.format(minutes: model.image.pauseMinutes))
        } header: {
            Text("3. Choose pause after roasting")
        } footer: {
            Text("How long the roasted beans wait before grinding and brewing, e.g. roast in the evening and brew in the morning.")
        }
    }

    private var writeSection: some View {
        Section {
            Button {
                Task { await model.writeTag() }
            } label: {
                Label(model.activity == .writing ? "Writing…" : "Write to a blank tag", systemImage: "square.and.pencil")
            }
            .disabled(!model.canWrite)
        } header: {
            Text(model.pauseEnabled ? "4. Write a new tag" : "3. Write a new tag")
        } footer: {
            Text("Only pages 4–15 are written. The tag's UID, lock bits and OTP (pages 0–3) are never changed, and used-up or locked tags are refused. Every write is read back and checked.")
        }
    }

    private var creditsSection: some View {
        Section {
            Text("Based on VerdeNFC by Bernd Trappe (Apache License 2.0), with tag research by Hackaverde, Craig Whyte and Michael Grundler.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
