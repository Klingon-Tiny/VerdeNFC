import SwiftUI

@main
struct VerdeNFCApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            TabView {
                TagView()
                    .tabItem { Label("Tag", systemImage: "wave.3.right") }
                RawDataView()
                    .tabItem { Label("Raw", systemImage: "tablecells") }
                DecodedView()
                    .tabItem { Label("Decoded", systemImage: "cup.and.saucer") }
            }
            .environmentObject(model)
        }
    }
}
