import UIKit

/// Collects the account identifier. AppCoordinator owns the SDK login request.
final class LoginViewController: UIViewController, UITextFieldDelegate {
    private static let rememberedUserIDKey = "LiveAPI.Login.LastUserID"
    private let content = LoginView()
    private let initialUserID: String
    private let onLogin: (String) -> Void
    private var busy = false

    init(userID: String? = nil, onLogin: @escaping (String) -> Void) {
        initialUserID = userID ?? UserDefaults.standard.string(forKey: Self.rememberedUserIDKey) ?? ""
        self.onLogin = onLogin
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(userID:onLogin:)") }

    override func loadView() { view = content }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        title = localize("LiveAPI.Login.Title")
        navigationItem.hidesBackButton = true
        content.userIDField.text = initialUserID
        content.userIDField.delegate = self
        content.userIDField.addTarget(self, action: #selector(rememberUserID), for: .editingChanged)
        content.submitButton.addTarget(self, action: #selector(submit), for: .touchUpInside)
    }

    func setBusy(_ busy: Bool) {
        self.busy = busy
        content.setBusy(busy)
    }

    func showError(_ message: String?) { content.showError(message) }

    func submitRememberedUserID() {
        guard !initialUserID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        loadViewIfNeeded()
        // Use the same validation and request path as a manual submission.
        submit()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        submit()
        return true
    }

    /// Remember only the entered identifier, never a signature or login credentials.
    @objc private func rememberUserID() {
        let userID = (content.userIDField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if userID.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.rememberedUserIDKey)
        } else {
            UserDefaults.standard.set(userID, forKey: Self.rememberedUserIDKey)
        }
    }

    @objc private func submit() {
        guard !busy else { return }
        let userID = (content.userIDField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard !userID.isEmpty, userID.rangeOfCharacter(from: invalid) == nil else {
            showError(localize("LiveAPI.Login.InvalidUserID"))
            return
        }
        content.userIDField.text = userID
        rememberUserID()
        view.endEditing(true)
        showError(nil)
        onLogin(userID)
    }
}
