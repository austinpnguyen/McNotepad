import SwiftUI

@main
struct McNotepadApp: App {
    @StateObject private var store = NoteStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .onOpenURL { url in
                    store.importFile(from: url)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .inactive || phase == .background {
                store.saveNow()
            } else if phase == .active {
                store.syncFromCloud()
            }
        }
    }
}
