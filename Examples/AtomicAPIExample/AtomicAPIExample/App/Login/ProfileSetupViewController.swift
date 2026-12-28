import AtomicXCore
import UIKit

/// The SDK profile write stays here so the sample exposes its input, callback and cleanup.
final class ProfileSetupViewController: UIViewController, UITextFieldDelegate {
    // Same preset collection as atomic_uikit's AvatarSelectorViewController.
    private static let avatarURLs = (1...20).map {
        "https://im.sdk.qcloud.com/download/tuikit-resource/avatar/avatar_\($0).png"
    }
    private static let imageCache = NSCache<NSString, UIImage>()
    private let content = ProfileSetupView(avatarCount: ProfileSetupViewController.avatarURLs.count)
    private let userID: String
    private let onComplete: () -> Void
    private var selectedAvatarURL = ""
    private var images: [String: UIImage] = [:]
    private var imageTasks: [String: URLSessionDataTask] = [:]
    private var generation = UUID()
    private var pendingSave: UUID?
    private var settleCallbacks: [() -> Void] = []
    private var invalidated = false
    private var completed = false

    init(userID: String, onComplete: @escaping () -> Void) {
        self.userID = userID
        self.onComplete = onComplete
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(userID:onComplete:)") }

    override func loadView() { view = content }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        title = localize("LiveAPI.Profile.Title")
        navigationItem.hidesBackButton = true
        let profile = LoginStore.shared.state.value.loginUserInfo
        let existing = profile?.userID == userID ? profile : nil
        let nickname = existing?.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        content.nicknameField.text = nickname.isEmpty ? randomNickname() : nickname
        let existingAvatar = existing?.avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        selectedAvatarURL = existingAvatar.isEmpty ? Self.avatarURLs[0] : existingAvatar
        content.nicknameField.delegate = self
        content.randomNicknameButton.addTarget(self, action: #selector(randomizeNickname), for: .touchUpInside)
        content.submitButton.addTarget(self, action: #selector(save), for: .touchUpInside)
        for (index, button) in content.avatarButtons.enumerated() {
            button.addAction(UIAction { [weak self] _ in
                guard let self, !self.invalidated, self.pendingSave == nil else { return }
                self.selectedAvatarURL = Self.avatarURLs[index]
                self.renderSelectedAvatar()
            }, for: .touchUpInside)
        }
        renderSelectedAvatar()
        for url in Set(Self.avatarURLs + [selectedAvatarURL]) { loadAvatar(url) }
    }

    override func willMove(toParent parent: UIViewController?) {
        if parent == nil, self.parent != nil { invalidateSession() }
        super.willMove(toParent: parent)
    }

    /// Invalidation hides all old UI effects immediately, but a non-cancelable SDK write
    /// must finish before the coordinator can start another account's login.
    func invalidateSession(onSettled: @escaping () -> Void = {}) {
        invalidated = true
        generation = UUID()
        imageTasks.values.forEach { $0.cancel() }
        imageTasks.removeAll()
        images.removeAll()
        if isViewLoaded {
            view.endEditing(true)
            content.setBusy(true)
        }
        if pendingSave != nil { settleCallbacks.append(onSettled) }
        else { onSettled() }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        save()
        return true
    }

    @objc private func randomizeNickname() {
        guard !invalidated, pendingSave == nil else { return }
        content.nicknameField.text = randomNickname()
    }

    private func randomNickname() -> String {
        localize("LiveAPI.Profile.NicknameFormat", String(Int.random(in: 1000...9999)))
    }

    @objc private func save() {
        guard !invalidated, !completed, pendingSave == nil else { return }
        let nickname = (content.nicknameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nickname.isEmpty, nickname.rangeOfCharacter(from: CharacterSet.controlCharacters.union(.newlines)) == nil else {
            content.showError(localize("LiveAPI.Profile.InvalidNickname"))
            return
        }
        guard isCurrentAccount else { return }
        view.endEditing(true)
        content.showError(nil)
        content.nicknameField.text = nickname
        let request = UUID()
        let operation = generation
        pendingSave = request
        content.setBusy(true)
        let profile = UserProfile(userID: userID, nickname: nickname, avatarURL: selectedAvatarURL)
        // Keep this request owner alive until the SDK callback drains, including after
        // account invalidation. Never unlock another login using a local timeout.
        LoginStore.shared.setSelfInfo(userProfile: profile) { [self] result in
            DispatchQueue.main.async { [self] in
                guard pendingSave == request else { return }
                pendingSave = nil
                let callbacks = settleCallbacks
                settleCallbacks.removeAll()
                callbacks.forEach { $0() }
                guard !invalidated, generation == operation, isCurrentAccount else { return }
                content.setBusy(false)
                switch result {
                case .success: finish()
                case .failure(let error):
                    content.showError(localize("LiveAPI.Profile.SaveFailed", error.code, error.message))
                }
            }
        }
    }

    private var isCurrentAccount: Bool {
        let state = LoginStore.shared.state.value
        return state.loginStatus == .logined && state.loginUserInfo?.userID == userID
    }

    private func finish() {
        guard !invalidated, !completed, isCurrentAccount else { return }
        completed = true
        invalidateSession()
        onComplete()
    }

    private func renderSelectedAvatar() {
        content.selectAvatar(at: Self.avatarURLs.firstIndex(of: selectedAvatarURL), image: images[selectedAvatarURL])
    }

    private func loadAvatar(_ address: String) {
        guard !invalidated, let url = URL(string: address),
              url.scheme == "https" || url.scheme == "http" else { return }
        if let cached = Self.imageCache.object(forKey: address as NSString) {
            displayAvatar(cached, address: address)
            return
        }
        let operation = generation
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                  let data, let image = UIImage(data: data) else {
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.invalidated, self.generation == operation else { return }
                    self.imageTasks[address] = nil
                }
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.invalidated, self.generation == operation else { return }
                self.imageTasks[address] = nil
                Self.imageCache.setObject(image, forKey: address as NSString)
                self.displayAvatar(image, address: address)
            }
        }
        imageTasks[address] = task
        task.resume()
    }

    private func displayAvatar(_ image: UIImage, address: String) {
        images[address] = image
        if let index = Self.avatarURLs.firstIndex(of: address) { content.setAvatarImage(image, at: index) }
        if selectedAvatarURL == address { renderSelectedAvatar() }
    }

    deinit { imageTasks.values.forEach { $0.cancel() } }
}
