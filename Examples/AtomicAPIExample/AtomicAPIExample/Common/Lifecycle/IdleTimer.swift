import UIKit

@MainActor
final class IdleTimer {
    private var previousValue: Bool?

    func disable() {
        guard previousValue == nil else { return }
        previousValue = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func restore() {
        guard let previousValue else { return }
        UIApplication.shared.isIdleTimerDisabled = previousValue
        self.previousValue = nil
    }
}
