import Foundation

let listener = NSXPCListener(machServiceName: HelperTrust.serviceName)
do {
    listener.setConnectionCodeSigningRequirement(try HelperTrust.clientRequirement())
} catch {
    NSLog("Could not configure the helper's client signing requirement: %@", error.localizedDescription)
    exit(EXIT_FAILURE)
}

let helper = SleepHelper()
listener.delegate = helper
helper.startIdleCountdown()
listener.activate()
dispatchMain()
