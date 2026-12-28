import AtomicXCore
import Combine
import OSLog
import UIKit

/// Login/profile APIs remain visible here and in ProfileSetupViewController.
final class AppCoordinator {
    private let window: UIWindow
    private let navigationController = ExampleNavigationController()
    private var hasStarted = false
    private var loginEvents: AnyCancellable?
    private var session = UUID()
    // Keep the SDK request slot occupied until its completion, even after account invalidation.
    private var pendingAuthentication: UUID?
    private var awaitingLoginProfile = false
    private var profileReadiness: AnyCancellable?
    private var profileReadinessTimeout: DispatchWorkItem?
    private var pendingProfileDrain: UUID?
    private var pendingNavigationReset: UUID?
    private var needsSessionCleanup = false
    private var currentUserID: String?
    private var profilePage: ProfileSetupViewController?
    private var exampleList: ExampleListViewController?
    private let logger = Logger(subsystem: "com.tencent.atomic.LiveAPIExample", category: "Authentication")
    private lazy var loginPage = LoginViewController { [weak self] userID in self?.login(userID: userID) }

    init(window: UIWindow) { self.window = window }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        window.rootViewController = navigationController
        navigationController.navigationBar.prefersLargeTitles = false
        loginEvents = LoginStore.shared.loginEventPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                switch event {
                case .kickedOffline:
                    self?.handleAccountInvalidation(localize("LiveAPI.Login.KickedOffline"))
                case .loginExpired:
                    self?.handleAccountInvalidation(localize("LiveAPI.Login.Expired"))
                @unknown default:
                    self?.handleAccountInvalidation(localize("LiveAPI.Login.StateChanged"))
                }
            }
        // Attempt the remembered account once at startup. Returning here after logout,
        // invalidation or failure keeps the form available for an explicit retry.
        replaceRoot(with: loginPage)
        loginPage.submitRememberedUserID()
    }

    private func login(userID: String) {
        guard currentUserID == nil, pendingAuthentication == nil, pendingProfileDrain == nil,
              pendingNavigationReset == nil, navigationController.topViewController === loginPage else { return }
        guard !userID.isEmpty else { return }
        guard let sdkAppID = Int32(exactly: SDKAPPID), sdkAppID > 0, !SECRETKEY.isEmpty else {
            loginPage.showError(localize("LiveAPI.Login.ConfigurationRequired"))
            return
        }
        let userSig = GenerateTestUserSig.genTestUserSig(identifier: userID)
        guard !userSig.isEmpty else {
            loginPage.showError(localize("LiveAPI.Login.SignatureFailed"))
            return
        }
        let operation = UUID()
        let generation = session
        pendingAuthentication = operation
        loginPage.showError(nil)
        updateLoginAvailability()

        // A previous invalidated login may have completed late. Finish its session before
        // starting another account; login and logout must never overlap on the shared store.
        if needsSessionCleanup || LoginStore.shared.state.value.loginStatus == .logined {
            LoginStore.shared.logout { [weak self] result in
                DispatchQueue.main.async {
                    guard let self, self.pendingAuthentication == operation else { return }
                    guard self.session == generation else { self.finishStaleAuthentication(); return }
                    switch result {
                    case .success:
                        self.needsSessionCleanup = false
                        self.performLogin(sdkAppID: sdkAppID, userID: userID, userSig: userSig,
                                          operation: operation, generation: generation)
                    case .failure(let error):
                        self.pendingAuthentication = nil
                        self.loginPage.showError(localize("LiveAPI.Login.LogOutFailed", error.code, error.message))
                        self.updateLoginAvailability()
                    }
                }
            }
        } else {
            performLogin(sdkAppID: sdkAppID, userID: userID, userSig: userSig,
                         operation: operation, generation: generation)
        }
    }

    private func performLogin(sdkAppID: Int32, userID: String, userSig: String,
                              operation: UUID, generation: UUID) {
        LoginStore.shared.login(sdkAppID: sdkAppID, userID: userID, userSig: userSig) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.pendingAuthentication == operation else { return }
                guard self.session == generation else { self.finishStaleAuthentication(); return }
                switch result {
                case .success:
                    self.awaitLoginProfile(userID: userID, operation: operation, generation: generation)
                case .failure(let error):
                    self.pendingAuthentication = nil
                    self.loginPage.showError(localize("LiveAPI.Login.Failed", error.code, error.message))
                    self.logger.error("Login failed: code \(error.code, privacy: .public)")
                }
                self.updateLoginAvailability()
            }
        }
    }

    private func awaitLoginProfile(userID: String, operation: UUID, generation: UUID) {
        awaitingLoginProfile = true
        profileReadiness = LoginStore.shared.state.subscribe()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self, self.session == generation, self.pendingAuthentication == operation,
                      self.awaitingLoginProfile, state.loginStatus == .logined,
                      let profile = state.loginUserInfo, profile.userID == userID else { return }
                self.finishProfileWait()
                self.currentUserID = userID
                self.needsSessionCleanup = false
                let hasNickname = !(profile.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
                let hasAvatar = !(profile.avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
                if hasNickname && hasAvatar {
                    self.showHome(userID: userID)
                } else {
                    self.showProfile(userID: userID, generation: generation)
                }
                self.logger.notice("Login succeeded")
            }
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.session == generation, self.pendingAuthentication == operation,
                  self.awaitingLoginProfile else { return }
            // login's completion has already returned; only the state snapshot is missing.
            self.finishProfileWait()
            self.needsSessionCleanup = true
            self.loginPage.showError(localize("LiveAPI.Login.ProfileUnavailable"))
            self.updateLoginAvailability()
        }
        profileReadinessTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
    }

    private func finishProfileWait() {
        awaitingLoginProfile = false
        profileReadiness?.cancel()
        profileReadiness = nil
        profileReadinessTimeout?.cancel()
        profileReadinessTimeout = nil
        pendingAuthentication = nil
    }

    private func finishStaleAuthentication() {
        pendingAuthentication = nil
        needsSessionCleanup = true
        updateLoginAvailability()
    }

    private func showProfile(userID: String, generation: UUID) {
        let page = ProfileSetupViewController(userID: userID) { [weak self] in
            guard let self, self.session == generation, self.currentUserID == userID,
                  self.profilePage != nil else { return }
            self.profilePage = nil
            self.showHome(userID: userID)
        }
        profilePage = page
        replaceRoot(with: page)
    }

    private func showHome(userID: String) {
        let home = makeExampleList(userID: userID)
        exampleList = home
        replaceRoot(with: home)
    }

    private func requestLogout() {
        guard let home = exampleList, navigationController.topViewController === home,
              pendingAuthentication == nil, currentUserID != nil, home.presentedViewController == nil else { return }
        let generation = session
        let alert = UIAlertController(title: localize("LiveAPI.Login.LogOut"),
                                      message: localize("LiveAPI.Login.LogOutConfirmation"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localize("LiveAPI.Common.Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localize("LiveAPI.Login.LogOut"), style: .destructive) { [weak self] _ in
            guard let self, self.session == generation else { return }
            self.logout(generation: generation)
        })
        home.present(alert, animated: true)
    }

    private func logout(generation: UUID) {
        guard pendingAuthentication == nil, currentUserID != nil else { return }
        let operation = UUID()
        pendingAuthentication = operation
        exampleList?.setActionsEnabled(false)
        LoginStore.shared.logout { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.pendingAuthentication == operation else { return }
                guard self.session == generation else { self.finishStaleAuthentication(); return }
                self.pendingAuthentication = nil
                switch result {
                case .success:
                    self.session = UUID()
                    self.currentUserID = nil
                    self.exampleList = nil
                    self.needsSessionCleanup = false
                    self.loginPage.showError(nil)
                    self.replaceRoot(with: self.loginPage)
                case .failure(let error):
                    self.exampleList?.setActionsEnabled(true)
                    self.presentLogoutFailure(localize("LiveAPI.Login.LogOutFailed", error.code, error.message),
                                              generation: generation)
                }
                self.updateLoginAvailability()
            }
        }
    }

    private func presentLogoutFailure(_ message: String, generation: UUID) {
        guard session == generation, pendingAuthentication == nil, let home = exampleList,
              navigationController.topViewController === home else { return }
        if let transition = home.presentedViewController?.transitionCoordinator ?? home.transitionCoordinator {
            let waiting = transition.animate(alongsideTransition: nil) { [weak self] _ in
                DispatchQueue.main.async { self?.presentLogoutFailure(message, generation: generation) }
            }
            if waiting { return }
        }
        if home.presentedViewController != nil {
            home.dismiss(animated: false) { [weak self] in
                self?.presentLogoutFailure(message, generation: generation)
            }
            return
        }
        let alert = UIAlertController(title: localize("LiveAPI.Login.LogOut"), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localize("LiveAPI.Common.OK"), style: .default))
        home.present(alert, animated: true)
    }

    private func handleAccountInvalidation(_ message: String) {
        session = UUID()
        if awaitingLoginProfile { finishProfileWait() }
        currentUserID = nil
        needsSessionCleanup = true
        exampleList?.setActionsEnabled(false)
        if let page = profilePage {
            profilePage = nil
            let drain = UUID()
            pendingProfileDrain = drain
            page.invalidateSession { [weak self] in
                guard let self, self.pendingProfileDrain == drain else { return }
                self.pendingProfileDrain = nil
                self.updateLoginAvailability()
            }
        }
        exampleList = nil
        loginPage.showError(message)
        replaceRoot(with: loginPage)
    }

    private func updateLoginAvailability() {
        loginPage.setBusy(pendingAuthentication != nil || pendingProfileDrain != nil || pendingNavigationReset != nil)
    }

    private func replaceRoot(with page: UIViewController) {
        let operation = UUID()
        pendingNavigationReset = operation
        updateLoginAvailability()
        finishNavigation(to: page, operation: operation)
    }

    private func finishNavigation(to page: UIViewController, operation: UUID) {
        guard pendingNavigationReset == operation else { return }
        if let transition = navigationController.presentedViewController?.transitionCoordinator ?? navigationController.transitionCoordinator {
            let waiting = transition.animate(alongsideTransition: nil) { [weak self] _ in
                DispatchQueue.main.async { self?.finishNavigation(to: page, operation: operation) }
            }
            if waiting { return }
        }
        if navigationController.presentedViewController != nil {
            navigationController.dismiss(animated: false) { [weak self] in
                DispatchQueue.main.async { self?.finishNavigation(to: page, operation: operation) }
            }
            return
        }
        // Removing a running example invokes its existing willMove cleanup path.
        navigationController.setViewControllers([page], animated: false)
        pendingNavigationReset = nil
        updateLoginAvailability()
    }

    private func makeExampleList(userID: String) -> ExampleListViewController {
        ExampleListViewController(
            userID: userID,
            onLogout: { [weak self] in self?.requestLogout() },
            destinations: [
                .startLive: { StartLiveViewController(userID: userID) },
                .liveList: { LiveListViewController() },
                .watchLive: { WatchLiveViewController() },
                .audienceCoGuest: { AudienceCoGuestViewController() },
                .hostCoGuestManagement: { HostCoGuestManagementViewController(userID: userID) },
                .coHost: { CoHostViewController(userID: userID) },
                .battle: { BattleViewController(userID: userID) },
                .deviceControl: { DeviceControlViewController() },
                .basicBeauty: { BasicBeautyViewController() },
                .audioEffect: { AudioEffectViewController(userID: userID) },
                .backgroundMusic: { BackgroundMusicViewController(userID: userID) },
                .barrage: { BarrageViewController() },
                .like: { LikeViewController() },
                .gift: { GiftViewController(userID: userID) },
                .audienceManagement: { AudienceManagementViewController(userID: userID) },
                .liveStatistics: { LiveStatisticsViewController(userID: userID) }
            ]
        )
    }
}
