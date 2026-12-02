import ServiceManagement
import SwiftUI

struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var state = KeepAwakeState()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let isOn = state.isOn {
                Label(isOn ? "Sleep prevented" : "Sleep allowed",
                      systemImage: isOn ? "cup.and.saucer.fill" : "cup.and.saucer")
                    .font(.headline)
            }
            switch state.status {
            case .enabled:
                if let isOn = state.isOn {
                    Button(isOn ? "Turn Lid Sleep Toggle Off" : "Turn Lid Sleep Toggle On") {
                        Task { await state.set(!isOn) }
                    }
                    .disabled(state.isChanging)
                } else {
                    Button("Read Sleep Setting") { state.refresh() }
                }
                Text("Open Control Center, click Edit Controls, and add Lid Sleep Toggle. You can then quit this app.")
                    .foregroundStyle(.secondary)
            case .requiresApproval:
                Text("Allow Lid Sleep Toggle to run in the background in Login Items & Extensions. macOS asks for this approval once.")
                Button("Open Login Items Settings") {
                    SMAppService.openSystemSettingsLoginItems()
                }
                .task { await state.waitForApproval() }
            case .notRegistered, .notFound:
                Button("Register Lid Sleep Toggle Helper") { state.prepareHelper() }
            @unknown default:
                Text("macOS could not determine the helper’s status.")
            }
            if let message = state.message {
                Text(message).foregroundStyle(.red).textSelection(.enabled)
            }
        }
        .padding(24)
        .frame(width: 365, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { state.prepareHelper() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { state.refresh() }
        }
    }
}
