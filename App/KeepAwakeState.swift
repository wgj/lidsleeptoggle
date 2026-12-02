import Observation
import ServiceManagement
import WidgetKit

@MainActor
@Observable
final class KeepAwakeState {
    private let service = SMAppService.daemon(plistName: "io.wgj.LidSleepToggle.Helper.plist")
    private(set) var status: SMAppService.Status = .notRegistered
    private(set) var isOn: Bool?
    private(set) var isChanging = false
    private var readError: String?
    private var operationError: String?

    var message: String? { readError ?? operationError }

    func refresh() {
        status = service.status
        do {
            isOn = try SleepSetting.isDisabled()
            readError = nil
        } catch {
            isOn = nil
            readError = error.localizedDescription
        }
    }

    func prepareHelper() {
        operationError = nil
        refresh()
        guard status == .notRegistered || status == .notFound else { return }
        do {
            try service.register()
        } catch {
            status = service.status
            if status != .requiresApproval && status != .enabled {
                operationError = "Could not register the Lid Sleep Toggle helper. \(error.localizedDescription)"
            }
        }
        refresh()
    }

    func waitForApproval() async {
        while status == .requiresApproval {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            status = service.status
        }
    }

    func set(_ desired: Bool) async {
        guard !isChanging else { return }
        isChanging = true
        operationError = nil
        defer {
            isChanging = false
            refresh()
            ControlCenter.shared.reloadControls(ofKind: SleepSetting.controlKind)
        }
        do {
            try await SleepHelperClient.setDisabled(desired)
        } catch {
            operationError = error.localizedDescription
        }
    }
}
