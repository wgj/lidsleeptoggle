import AppIntents

struct SetKeepAwakeIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Set Lid Sleep Toggle"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Lid Sleep Toggle")
    var value: Bool

    func perform() async throws -> some IntentResult {
        try await SleepHelperClient.setDisabled(value)
        return .result()
    }
}
