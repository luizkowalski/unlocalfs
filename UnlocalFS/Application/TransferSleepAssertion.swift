import Foundation
import IOKit.pwr_mgt

@MainActor final class TransferSleepAssertion {
    private var assertion: IOPMAssertionID?
    private let timeout: TimeInterval = 10

    func renew() {
        if let assertion {
            if IOPMAssertionSetProperty(assertion, kIOPMAssertionTimeoutKey as CFString, timeout as NSNumber) == kIOReturnSuccess {
                return
            }
            IOPMAssertionRelease(assertion)
            self.assertion = nil
        }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithDescription(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString, "UnlocalFS file transfer" as CFString,
            nil, nil, nil, timeout, kIOPMAssertionTimeoutActionRelease as CFString, &id,
        )
        if result == kIOReturnSuccess { assertion = id }
    }
}
