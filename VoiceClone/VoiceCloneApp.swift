import SwiftUI

@main
struct VoiceCloneApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            PeopleListView()
                .environment(appState)
        }
    }
}
