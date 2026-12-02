import Foundation

final class SleepHelper: NSObject, NSXPCListenerDelegate, SleepHelperProtocol, @unchecked Sendable {
    // This queue orders requests from all connections, reply completions, and the idle exit.
    private let queue = DispatchQueue(label: "io.wgj.LidSleepToggle.Helper.requests")
    private var idleExit: DispatchWorkItem?
    private var outstandingRequests = 0
    private let readDisabled: () throws -> Bool
    private let writeDisabled: (Bool) throws -> Void

    init(readDisabled: @escaping () throws -> Bool = SleepSetting.isDisabled,
         writeDisabled: @escaping (Bool) throws -> Void = SleepHelper.runPMSet) {
        self.readDisabled = readDisabled
        self.writeDisabled = writeDisabled
    }

    func startIdleCountdown() {
        queue.async { self.scheduleIdleExitIfIdle() }
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        startIdleCountdown()
        connection.exportedInterface = NSXPCInterface(with: SleepHelperProtocol.self)
        connection.exportedObject = self
        connection.activate()
        return true
    }

    func setDisabled(_ value: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void) {
        guard let connection = NSXPCConnection.current() else {
            reply(false, "The request has no XPC connection.")
            return
        }
        queue.async {
            self.idleExit?.cancel()
            self.idleExit = nil
            self.outstandingRequests += 1
            do {
                try self.apply(value)
                reply(value, nil)
            } catch {
                reply(false, error.localizedDescription)
            }

            // Calling the reply block queues a send. Keep the request active until it drains.
            connection.scheduleSendBarrierBlock {
                self.queue.async {
                    self.outstandingRequests -= 1
                    self.scheduleIdleExitIfIdle()
                }
            }
        }
    }

    private func scheduleIdleExitIfIdle() {
        dispatchPrecondition(condition: .onQueue(queue))
        guard outstandingRequests == 0 else { return }
        idleExit?.cancel()
        let exitWork = DispatchWorkItem { exit(EXIT_SUCCESS) }
        idleExit = exitWork
        queue.asyncAfter(deadline: .now() + .seconds(20), execute: exitWork)
    }

    private func apply(_ value: Bool) throws {
        guard try readDisabled() != value else { return }
        try writeDisabled(value)
        guard try readDisabled() == value else {
            throw SleepSettingError("SleepDisabled did not match the requested value after pmset finished.")
        }
    }

    private static func runPMSet(_ value: Bool) throws {
        let pmset = Process()
        pmset.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        pmset.arguments = ["-a", "disablesleep", value ? "1" : "0"]
        try pmset.run()
        pmset.waitUntilExit()
        guard pmset.terminationReason == .exit, pmset.terminationStatus == 0 else {
            throw SleepSettingError("pmset failed with status \(pmset.terminationStatus).")
        }
    }
}
