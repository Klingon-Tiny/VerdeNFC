import SwiftUI
import UIKit

/// All 20 pages of the current tag image, as hex.
struct RawDataView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(0..<TagImage.pageCount, id: \.self) { page in
                        HStack(spacing: 16) {
                            Text(page < 10 ? "0\(page)" : "\(page)")
                                .foregroundStyle(.secondary)
                            Text(model.image.pageHex(page))
                                .font(.system(.body, design: .monospaced))
                            Spacer()
                            Text(TagImage.pageRole(page))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(TagImage.writablePages.contains(page) ? Color.accentColor.opacity(0.08) : nil)
                    }
                } header: {
                    Text("Tag memory · 20 pages × 4 bytes")
                } footer: {
                    Text("Highlighted pages are the ones written to a destination tag. Pages 0–3 always come from the destination tag itself.")
                }
            }
            .navigationTitle("Raw data")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        UIPasteboard.general.string = model.image.dumpText
                        model.status = .info("Dump copied to the clipboard.")
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                }
            }
        }
    }
}
