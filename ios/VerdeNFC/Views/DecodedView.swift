import SwiftUI

/// The tag image decoded into recipe steps, command and checksums.
struct DecodedView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                if model.image.isEmpty {
                    Text("Load a profile, a dump file or a tag first.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(TagDecoder.sections(for: model.image, tagInfo: model.lastTagInfo)) { section in
                        Section {
                            ForEach(section.rows) { row in
                                LabeledContent(row.label) {
                                    Text(row.value)
                                        .font(.system(.callout, design: .monospaced))
                                        .multilineTextAlignment(.trailing)
                                }
                            }
                        } header: {
                            Text(section.title)
                        }
                    }
                }
            }
            .navigationTitle("Decoded")
        }
    }
}
