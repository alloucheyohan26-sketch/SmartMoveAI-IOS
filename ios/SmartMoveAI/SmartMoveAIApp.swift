import SwiftUI

@main
struct SmartMoveAIApp: App {
    @StateObject private var recorder = Recorder.shared

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                HomeView()
            }
            .environmentObject(recorder)
            .tint(.smBlue)
            .preferredColorScheme(.light)
        }
    }
}
