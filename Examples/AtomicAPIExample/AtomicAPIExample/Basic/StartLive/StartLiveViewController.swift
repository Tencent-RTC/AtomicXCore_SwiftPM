import AtomicXCore
import Combine
import UIKit

/// Preview on entry. By default, the host taps Start to publish.
class StartLiveViewController: LiveVideoViewController {
    private let pusher = AtomicPusher.shared
    private let devices = DeviceStore.shared
    private let liveView = AtomicLiveView(viewType: .pushView)
    private var permissionRequest: Task<Void, Never>?
    private var sessionID: UUID?
    let liveID: String
    let startLiveButton = UIButton(type: .system)
    private let idleTimer = IdleTimer()
    private var subscriptions = Set<AnyCancellable>()
    private enum Phase { case preparing, ready, starting, live, finished }
    private var phase = Phase.preparing

    init(userID: String) {
        let id = "live_\(userID)"
        liveID = id.utf8.count <= 48 && !id.contains("?") ? id : "live_\(UUID().uuidString)"
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:)") }

    // 1. Bind the preview and open the devices the user authorized.
    private func bindPreviewAndRequestPermissions() {
        pusher.setView(liveView)
        observePusher()

        permissionRequest = CapturePermission.request { [weak self] camera, mic in
            guard let self, self.phase == .preparing else { return }
            self.sessionID = UUID()
            if camera {
                self.devices.openLocalCamera(isFront: true, completion: self.captureResult("LiveAPI.Common.Camera"))
            }
            if mic {
                self.devices.openLocalMicrophone(completion: self.captureResult("LiveAPI.Common.Microphone"))
            }
            self.phase = .ready
            self.didPreparePreview()
            if !camera || !mic {
                let device = localize(camera ? "LiveAPI.Common.Microphone" : "LiveAPI.Common.Camera")
                self.showMessage(localize("LiveAPI.StartLive.PermissionMessage", device))
            }
        }
    }

    // 2. Publish the preview. CONNECTED confirms the start.
    func startLive() {
        guard phase == .ready else { return }
        phase = .starting
        showMessage(nil)
        setButtonState(startLiveButton, titleKey: "LiveAPI.Home.Connecting", enabled: false)

        let config = PusherInfo(liveID: liveID, liveName: localize("LiveAPI.StartLive.DefaultTitle"))
        pusher.startPush(config: config)
    }

    // 3. Stop publishing, close capture and release the pusher.
    func stopLive(pushEnded: Bool = false) {
        guard !subscriptions.isEmpty else { return }
        permissionRequest?.cancel()
        permissionRequest = nil
        sessionID = nil
        subscriptions.removeAll()

        if !pushEnded && (phase == .starting || phase == .live) {
            pusher.stopPush()
        }
        devices.closeLocalCamera()
        devices.closeLocalMicrophone()
        pusher.release()

        phase = .finished
        removeVideoView()
        idleTimer.restore()
    }

    // MARK: - SDK callbacks

    private func captureResult(_ key: String) -> CompletionClosure {
        { [weak self, sessionID] result in
            guard case .failure(let error) = result else { return }
            DispatchQueue.main.async {
                guard let self, self.sessionID == sessionID else { return }
                self.showMessage(
                    localize("LiveAPI.StartLive.CaptureStartFailed", localize(key), error.code, error.message))
            }
        }
    }

    private func observePusher() {
        pusher.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] state in
            guard let self, state.pusherInfo.liveID == self.liveID else { return }
            if self.phase == .starting, state.networkState == .CONNECTED {
                self.phase = .live
                self.idleTimer.disable()
                self.didStartLive()
            }
        }.store(in: &subscriptions)
        pusher.pusherEvent.receive(on: DispatchQueue.main).sink { [weak self] event in
            guard let self, self.phase == .starting || self.phase == .live else { return }
            switch event {
            case .pusherError(let code, let detail) where code != .OK:
                let error = localize("LiveAPI.StartLive.StartFailed", code.rawValue, detail)
                if self.phase == .starting && code != .ERROR_UPDATE_CONFIG_REQUEST_FAILED {
                    self.handlePushEnded(retry: error)
                } else {
                    self.showMessage(error)
                }
            case .kickedOut(_, let detail):
                self.handlePushEnded(retry: self.phase == .starting ? detail : nil)
            case .liveEnded:
                self.handlePushEnded(
                    retry: self.phase == .starting ? localize("LiveAPI.StartLive.ConnectionFailed") : nil)
            default: break
            }
        }.store(in: &subscriptions)
    }

    private func handlePushEnded(retry error: String?) {
        stopLive(pushEnded: true)
        presentedViewController?.dismiss(animated: false)
        if let error {
            handleStartFailure(error)
        } else {
            navigationController?.popViewController(animated: true)
        }
    }

    // MARK: - Preview and live callbacks

    func didPreparePreview() {
        setButtonState(startLiveButton, titleKey: "LiveAPI.StartLive.Start")
    }

    func didStartLive() {
        setButtonState(startLiveButton, titleKey: "LiveAPI.StartLive.End")
    }

    func handleStartFailure(_ message: String) {
        startPreview()
        showMessage(message)
    }

    // MARK: - Controls and navigation

    override func setupControls() {
        title = localize("LiveAPI.StartLive.Title")
        setupVideoLayout(identifier: "startLive", button: startLiveButton, onTap: #selector(handleStartLiveButtonTap))
        startLiveButton.accessibilityIdentifier = "startLive.start"
        liveIDField.text = liveID
        liveIDField.isEnabled = false
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: localize("LiveAPI.Common.Back"),
            style: .plain, target: self, action: #selector(goBack))
    }

    func startPreview() {
        phase = .preparing
        setButtonState(startLiveButton, titleKey: "LiveAPI.StartLive.Start", enabled: false)
        addVideoView(liveView)
        bindPreviewAndRequestPermissions()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if phase == .preparing && subscriptions.isEmpty { startPreview() }
    }

    @objc private func handleStartLiveButtonTap() {
        if phase == .live { goBack() } else { startLive() }
    }

    @objc private func goBack() {
        guard presentedViewController == nil, phase != .finished else { return }
        if phase == .preparing || phase == .ready {
            navigationController?.popViewController(animated: true)
            return
        }
        let starting = phase == .starting
        confirmExit(
            title: localize(starting ? "LiveAPI.StartLive.CancelStartTitle" : "LiveAPI.StartLive.EndTitle"),
            action: localize(starting ? "LiveAPI.StartLive.CancelStart" : "LiveAPI.StartLive.End")
        ) { [weak self] in
            guard let self, self.phase == .starting || self.phase == .live else { return }
            self.stopLive()
            self.navigationController?.popViewController(animated: true)
        }
    }

    override func willMove(toParent parent: UIViewController?) {
        if parent == nil { stopLive() }
        super.willMove(toParent: parent)
    }
}
