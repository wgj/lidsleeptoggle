import SwiftUI

@main
struct LidSleepToggleApp: App {
    var body: some Scene {
        Window("Lid Sleep Toggle", id: "setup") {
            SetupView()
        }
        .windowResizability(.contentSize)
    }
}
