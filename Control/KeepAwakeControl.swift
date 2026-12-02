import AppIntents
import SwiftUI
import WidgetKit

@main
struct LidSleepControlBundle: WidgetBundle {
    var body: some Widget {
        KeepAwakeControl()
    }
}

struct KeepAwakeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: SleepSetting.controlKind,
            provider: KeepAwakeValueProvider()
        ) { isOn in
            ControlWidgetToggle("Lid Sleep Toggle", isOn: isOn, action: SetKeepAwakeIntent()) { enabled in
                Label(enabled ? "Sleep prevented" : "Sleep allowed", systemImage: enabled ? "cup.and.saucer.fill" : "cup.and.saucer")
            }
        }
        .displayName("Lid Sleep Toggle")
        .description("Turn on to prevent system sleep, even when the lid is closed. Turn off to allow sleep.")
    }
}

private struct KeepAwakeValueProvider: ControlValueProvider {
    let previewValue = false

    func currentValue() async throws -> Bool {
        try SleepSetting.isDisabled()
    }
}
