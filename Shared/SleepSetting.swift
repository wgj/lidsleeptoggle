import Foundation

enum SleepSetting {
    static let controlKind = "io.wgj.LidSleepToggle.KeepAwake"

    static func isDisabled() throws -> Bool {
        let pmset = Process()
        pmset.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        pmset.arguments = ["-g"]
        let output = Pipe()
        pmset.standardOutput = output
        try pmset.run()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        pmset.waitUntilExit()
        guard pmset.terminationReason == .exit, pmset.terminationStatus == 0 else {
            throw SleepSettingError("pmset -g failed with status \(pmset.terminationStatus).")
        }
        // Assertion owner names can contain non-UTF-8 bytes. The setting and headings are ASCII.
        return try parseReport(String(decoding: data, as: UTF8.self))
    }

    static func parseReport(_ report: String) throws -> Bool {
        let lines = report.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        let system = "System-wide power settings:"
        let current = "Currently in use:"
        let invalid = SleepSettingError("Could not determine SleepDisabled from the pmset -g report.")
        guard lines.first == system || lines.first == current else { throw invalid }

        let boundary = lines.firstIndex(of: current) ?? lines.endIndex
        var disabled: Bool?
        for line in lines.prefix(boundary).dropFirst() {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard let key = fields.first else { continue }
            if key.hasPrefix("SleepDisabled") {
                guard disabled == nil, key == "SleepDisabled", fields.count == 2,
                      fields[1] == "0" || fields[1] == "1" else { throw invalid }
                disabled = fields[1] == "1"
            }
        }
        if let disabled { return disabled }

        // pmset omits an unset key (and can omit the whole system-wide section).
        // powerd enables this flag only for kCFBooleanTrue. Require a recognizable
        // live profile before treating absence as the default. The sleep timer's
        // value and any listed sleep assertions do not determine this flag.
        // https://github.com/apple-oss-distributions/PowerManagement/blob/d415e45501842834a280930c3eed9186544a67f0/pmset/pmset.m#L1184-L1199
        // https://github.com/apple-oss-distributions/PowerManagement/blob/d415e45501842834a280930c3eed9186544a67f0/pmconfigd/PMSettings.m#L1330-L1347
        let hasLiveProfile = lines[boundary...].dropFirst().contains { line in
            let fields = line.split(whereSeparator: \.isWhitespace)
            return fields.count >= 2 && fields[0] == "sleep" && UInt(fields[1]) != nil
        }
        guard hasLiveProfile else { throw invalid }
        return false
    }
}

struct SleepSettingError: LocalizedError {
    let errorDescription: String?

    init(_ description: String) {
        errorDescription = description
    }
}
