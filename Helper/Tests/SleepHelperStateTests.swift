#if LID_SLEEP_HELPER_TESTS
import Foundation

// Run from the repository root:
// scratch=$(mktemp -d)
// xcrun swiftc -D LID_SLEEP_HELPER_TESTS Helper/SleepHelper.swift Helper/Tests/SleepHelperStateTests.swift Shared/{SleepSetting,HelperConnection}.swift -o "$scratch/test-states" && "$scratch/test-states"
@main
enum SleepHelperStateTests {
    static func main() {
        var disabled = false
        var reads = 0
        var writes: [Bool] = []
        let helper = SleepHelper(readDisabled: {
            reads += 1
            return disabled
        }, writeDisabled: { value in
            writes.append(value)
            disabled = value
        })

        let listener = NSXPCListener.anonymous()
        listener.delegate = helper
        listener.activate()
        let connection = NSXPCConnection(listenerEndpoint: listener.endpoint)
        connection.remoteObjectInterface = NSXPCInterface(with: SleepHelperProtocol.self)
        connection.activate()
        defer {
            connection.invalidate()
            listener.invalidate()
        }

        let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { error in
            fatalError(error.localizedDescription)
        } as! SleepHelperProtocol
        withExtendedLifetime(helper) {
            for desired in [false, true, true, false, false] {
                proxy.setDisabled(desired) { observed, message in
                    precondition(message == nil && observed == desired, "Incorrect reply for \(desired)")
                }
            }
        }
        precondition(writes == [true, false], "Each change must write exactly once")
        precondition(reads == 7, "Each write must also be read back")
        print("PASS: both verified reply values, idempotent writes, and read-back")
    }
}
#endif
