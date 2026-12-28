import Combine
import UIKit

enum AppLifecycleObserver {
    @MainActor
    static func observe(_ onChange: @escaping (_ isInBackground: Bool) -> Void) -> AnyCancellable {
        let center = NotificationCenter.default
        var isInBackground = UIApplication.shared.applicationState == .background
        if isInBackground { onChange(true) }
        return center.publisher(for: UIApplication.didEnterBackgroundNotification)
            .merge(with: center.publisher(for: UIApplication.didBecomeActiveNotification))
            .sink { notification in
                let background = notification.name == UIApplication.didEnterBackgroundNotification
                guard background != isInBackground else { return }
                isInBackground = background
                onChange(background)
            }
    }
}
