import Foundation
import Security
import os

@objc protocol SleepHelperProtocol {
    /// On success, reply with the verified SleepDisabled value and nil. On failure, supply a message.
    func setDisabled(_ value: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void)
}

enum HelperTrust {
    static let serviceName = "io.wgj.LidSleepToggle.Helper"

    static func clientRequirement() throws -> String {
        try requirement(for: #"identifier "io.wgj.LidSleepToggle" or identifier "io.wgj.LidSleepToggle.Control""#)
    }

    fileprivate static func helperRequirement() throws -> String {
        try requirement(for: "identifier \"\(serviceName)\"")
    }

    fileprivate static func checkClientForRetry() throws {
        // A listener that rejects our identity can surface as a bare NSXPCConnectionInterrupted.
        let expression = try clientRequirement()
        var requirement: SecRequirement?
        var code: SecCode?
        guard SecRequirementCreateWithString(expression as CFString, [], &requirement) == errSecSuccess,
              let requirement, SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCheckValidity(code, [], requirement) == errSecSuccess else {
            throw SleepSettingError("Only the signed Lid Sleep Toggle app or its control can use the helper. Reinstall the app.")
        }
    }

    private static func requirement(for identifiers: String) throws -> String {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let team = (info as NSDictionary?)?[kSecCodeInfoTeamIdentifier] as? String,
              team.range(of: #"\A[A-Z0-9]{10}\z"#, options: .regularExpression) != nil else {
            throw SleepSettingError("Could not identify the signing team. Install a team-signed copy of Lid Sleep Toggle.")
        }
        return "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\" and (\(identifiers))"
    }
}

enum SleepHelperClient {
    static func setDisabled(_ desired: Bool) async throws {
        try await setDisabled(desired, timeout: .seconds(5)) {
            NSXPCConnection(machServiceName: HelperTrust.serviceName, options: .privileged)
        }
    }

    static func setDisabled(_ desired: Bool, timeout: DispatchTimeInterval,
                            makeConnection: @Sendable () -> NSXPCConnection) async throws {
        let requirement = try HelperTrust.helperRequirement()
        for attempt in 0..<2 {
            try Task.checkCancellation()
            let connection = makeConnection()
            connection.remoteObjectInterface = NSXPCInterface(with: SleepHelperProtocol.self)
            connection.setCodeSigningRequirement(requirement)
            connection.activate()
            defer { connection.invalidate() }

            do {
                try await send(desired, over: connection, timeout: timeout)
                return
            } catch is Interrupted {
                // An idle helper can exit during delivery. Replay the same target on a fresh connection.
                if attempt == 0 { try HelperTrust.checkClientForRetry() }
            }
        }
        throw SleepSettingError("The helper connection was interrupted twice. Open Lid Sleep Toggle and check the helper status.")
    }

    private struct Interrupted: Error {}

    private static func send(_ desired: Bool, over connection: NSXPCConnection, timeout: DispatchTimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let pending = OSAllocatedUnfairLock(initialState: Optional(continuation))
            let finish: @Sendable (Result<Void, Error>) -> Void = { result in
                let waiting = pending.withLock { pending in
                    let waiting = pending
                    pending = nil
                    return waiting
                }
                waiting?.resume(with: result)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                finish(.failure(SleepSettingError("The helper did not reply in time. Check the current Lid Sleep Toggle setting before trying again.")))
            }

            // XPC delivers the call-specific reply or error. Connection-wide handlers have no ordering
            // guarantee and could mask a signing or permission error with a generic interruption.
            let proxy = connection.remoteObjectProxyWithErrorHandler { error in
                finish(.failure(connectionError(error as NSError)))
            }
            guard let helper = proxy as? SleepHelperProtocol else {
                finish(.failure(SleepSettingError("Could not open the helper interface. Reinstall Lid Sleep Toggle.")))
                return
            }
            helper.setDisabled(desired) { observed, message in
                if let message {
                    finish(.failure(SleepSettingError(message.isEmpty ? "The helper could not change the sleep setting." : message)))
                } else if observed != desired {
                    finish(.failure(SleepSettingError("The helper reported a different sleep setting. Check the current setting in Lid Sleep Toggle.")))
                } else {
                    finish(.success(()))
                }
            }
        }
    }

    private static func connectionError(_ error: NSError) -> Error {
        if error.domain == NSCocoaErrorDomain {
            switch error.code {
            case NSXPCConnectionInterrupted where error.userInfo[NSUnderlyingErrorKey] == nil:
                return Interrupted()
            case NSXPCConnectionCodeSigningRequirementFailure:
                return SleepSettingError("The app and helper could not verify each other’s signatures. Reinstall a matching signed copy of Lid Sleep Toggle.")
            default:
                break
            }
        }
        return SleepSettingError("Open Lid Sleep Toggle and check that its helper is enabled. \(error.localizedDescription)")
    }
}
