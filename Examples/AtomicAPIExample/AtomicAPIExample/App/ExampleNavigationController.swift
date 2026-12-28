import UIKit

/// Let video pages choose a readable status-bar style without replacing the system bar.
final class ExampleNavigationController: UINavigationController {
    override var childForStatusBarStyle: UIViewController? { topViewController }
    override var childForStatusBarHidden: UIViewController? { topViewController }
}
