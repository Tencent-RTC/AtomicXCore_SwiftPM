import AtomicXCore
import Combine
import UIKit

/// Join the channel directly. Show video and start capture only when we have a seat.
final class AudienceCoGuestViewController: LiveVideoViewController {
    private enum Phase: String {
        case idle = "Enter"
        case joining = "Joining"
        case ready = "Apply"
        case sending = "Sending"
        case waiting = "Cancel"
        case cancelling = "Cancelling"
        case accepted = "Connecting"
        case connected = "Leave"
        case leaving = "Leaving"
    }

    private var player: AtomicPlayer?
    private var liveID: String?
    private var guest: CoGuestStore?
    private var seats: LiveSeatStore?
    private let devices = DeviceStore.shared
    private var subscriptions = Set<AnyCancellable>()

    let coGuestButton = UIButton(type: .system)
    private let idleTimer = IdleTimer()
    private var phase = Phase.idle
    private var cameraRequestID: UUID? { didSet { refreshDeviceButtons() } }
    private var microphoneRequestID: UUID? { didSet { refreshDeviceButtons() } }
    // Serialize system permission prompts without waiting for SDK capture callbacks.
    private var permissionTask: Task<Void, Never>?

    private var localSeat: SeatUserInfo? {
        guard let liveID, let userID = LoginStore.shared.state.value.loginUserInfo?.userID else { return nil }
        return guest?.state.value.connected.first {
            $0.userID == userID && ($0.liveID.isEmpty || $0.liveID == liveID)
        }
    }

    override func setupControls() {
        title = localize("LiveAPI.Home.AudienceCoGuest.Title")
        liveIDField.accessibilityIdentifier = "coGuest.liveID"
        bindButton(coGuestButton, identifier: "coGuest.seatAction", onTap: #selector(handleCoGuestButtonTap))
        bindButton(cameraButton, identifier: "coGuest.camera", onTap: #selector(toggleCamera))
        bindButton(microphoneButton, identifier: "coGuest.microphone", onTap: #selector(toggleMicrophone))
        setupVideoLayout(button: coGuestButton, secondaryButtons: [microphoneButton, cameraButton])
        setVideoAreaVisible(false)
        updatePhase(.idle)
    }

    @objc private func handleCoGuestButtonTap() {
        switch phase {
        case .idle: joinChannel()
        case .ready: applyForSeat()
        case .waiting: cancelApplication()
        case .connected: leaveSeat()
        default: break
        }
    }

    private func joinChannel() {
        guard let liveID = validatedLiveID() else { return }
        let player = AtomicPlayer()
        self.player = player
        updatePhase(.joining)
        observeChannelEvents(player)
        player.joinChannel(liveID: liveID) { [weak self, weak player] result in
            DispatchQueue.main.async {
                guard let self, let player, self.player === player, self.phase == .joining else { return }
                switch result {
                case .success: self.observeCoGuestSession(liveID)
                case .failure(let error): self.leaveChannel(self.formatSDKError(error))
                }
            }
        }
    }

    private func applyForSeat() {
        updatePhase(.sending)
        guest?.applyForSeat(timeout: 60, extraInfo: nil) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.phase == .sending else { return }
                switch result {
                case .success: self.updatePhase(.waiting)
                case .failure(let error): self.updatePhase(.ready, self.formatSDKError(error))
                }
            }
        }
    }

    private func cancelApplication() {
        updatePhase(.cancelling)
        guest?.cancelApplication { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.phase == .cancelling else { return }
                switch result {
                case .success: self.updatePhase(.ready)
                case .failure(let error): self.updatePhase(.waiting, self.formatSDKError(error))
                }
            }
        }
    }

    private func leaveSeat() {
        updatePhase(.leaving)
        guest?.disConnect { [weak self] result in
            // On success, wait for the SDK to remove our seat before closing capture.
            guard case .failure(let error) = result else { return }
            DispatchQueue.main.async {
                guard let self, self.phase == .leaving, self.localSeat != nil else { return }
                self.bindSeatVideoIfNeeded()
                self.updatePhase(.connected, self.formatSDKError(error))
            }
        }
    }

    private func observeChannelEvents(_ player: AtomicPlayer) {
        player.playerEvent.receive(on: DispatchQueue.main).sink { [weak self, weak player] event in
            guard let self, let player, self.player === player else { return }
            switch event {
            case .playerError(let code, let detail):
                self.leaveChannel(localize("LiveAPI.CoGuest.Failed", code.rawValue, detail))
            case .liveEnded(let reason):
                let key = reason == .ENDED_BY_HOST ? "LiveAPI.WatchLive.EndedByHost" : "LiveAPI.WatchLive.EndedByServer"
                self.leaveChannel(localize(key))
            case .kickedOut(_, let detail):
                self.leaveChannel(detail.isEmpty ? localize("LiveAPI.WatchLive.LeftRoom") : detail)
            default: break
            }
        }.store(in: &subscriptions)
    }

    private func observeCoGuestSession(_ liveID: String) {
        self.liveID = liveID
        guest = CoGuestStore.create(liveID: liveID)
        seats = LiveSeatStore.create(liveID: liveID)
        updatePhase(.ready)

        AppLifecycleObserver.observe { [weak player] isInBackground in
            player?.setVolume(isInBackground ? 0 : 100)
        }.store(in: &subscriptions)

        guest?.guestEventPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
            guard let self, [.sending, .waiting, .cancelling].contains(self.phase) else { return }
            switch event {
            case .onGuestApplicationResponded(true, _) where self.phase != .cancelling:
                self.updatePhase(.accepted)
            case .onGuestApplicationResponded(false, _):
                self.updatePhase(.ready, localize("LiveAPI.CoGuest.Rejected"))
            case .onGuestApplicationNoResponse(let reason):
                let key = reason == .timeout ? "LiveAPI.CoGuest.Timeout" : "LiveAPI.CoGuest.AlreadySeated"
                self.updatePhase(.ready, localize(key))
            default: break
            }
        }.store(in: &subscriptions)

        guest?.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.handleLocalSeatChange()
        }.store(in: &subscriptions)

        devices.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.refreshDeviceButtons()
        }.store(in: &subscriptions)

        seats?.liveSeatEventPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
            guard let self, self.phase == .connected || self.phase == .leaving else { return }
            if case .onLocalCameraClosedByAdmin = event { self.devices.closeLocalCamera() }
            if case .onLocalMicrophoneClosedByAdmin = event { self.devices.closeLocalMicrophone() }
        }.store(in: &subscriptions)
    }

    private func handleLocalSeatChange() {
        if localSeat == nil {
            guard phase == .connected || phase == .leaving else { return }
            stopSeatMedia()
            updatePhase(.ready, phase == .connected ? localize("LiveAPI.CoGuest.Removed") : nil)
        } else if [.sending, .waiting, .accepted].contains(phase) {
            bindSeatVideoIfNeeded()
            updatePhase(.connected)
            openLocalCamera()
            openLocalMicrophone()
        } else if phase == .cancelling || phase == .ready {
            leaveSeat()
        } else {
            refreshDeviceButtons()
        }
    }

    private func bindSeatVideoIfNeeded() {
        guard videoContainer.isHidden, let liveID else { return }
        let liveView = AtomicLiveView(viewType: .playView)
        liveView.setLiveID(liveID)
        idleTimer.disable()
        if UIApplication.shared.applicationState == .background { player?.setVolume(0) }
        updateSeatVideo(liveView)
    }

    @objc private func toggleCamera() {
        guard phase == .connected, cameraButton.isEnabled else { return }
        if devices.state.value.cameraStatus == .on {
            devices.closeLocalCamera()
        } else {
            openLocalCamera()
        }
    }

    @objc private func toggleMicrophone() {
        guard phase == .connected, microphoneButton.isEnabled else { return }
        if devices.state.value.microphoneStatus == .on {
            devices.closeLocalMicrophone()
        } else {
            openLocalMicrophone()
        }
    }

    private func openLocalCamera() {
        guard cameraRequestID == nil, localSeat?.allowOpenCamera == true else { return }
        let requestID = UUID()
        cameraRequestID = requestID
        permissionTask = Task { [weak self, previous = permissionTask] in
            await previous?.value
            guard self?.cameraRequestID == requestID else { return }
            guard self?.phase == .connected, self?.localSeat?.allowOpenCamera == true else {
                self?.cameraRequestID = nil
                return
            }
            let denial = await CapturePermission.requestDeviceAccess(.video)
            guard let self, self.cameraRequestID == requestID else { return }
            guard self.phase == .connected, self.localSeat?.allowOpenCamera == true, denial == nil else {
                self.cameraRequestID = nil
                if let denial, self.phase == .connected { self.showMessage(denial) }
                return
            }
            self.devices.openLocalCamera(isFront: true) { [weak self] result in
                DispatchQueue.main.async {
                    guard let self, self.cameraRequestID == requestID else { return }
                    self.cameraRequestID = nil
                    if self.phase == .connected, case .failure(let error) = result {
                        self.showMessage(self.formatSDKError(error))
                    }
                }
            }
        }
    }

    private func openLocalMicrophone() {
        guard microphoneRequestID == nil, localSeat?.allowOpenMicrophone == true else { return }
        let requestID = UUID()
        microphoneRequestID = requestID
        permissionTask = Task { [weak self, previous = permissionTask] in
            await previous?.value
            guard self?.microphoneRequestID == requestID else { return }
            guard self?.phase == .connected, self?.localSeat?.allowOpenMicrophone == true else {
                self?.microphoneRequestID = nil
                return
            }
            let denial = await CapturePermission.requestDeviceAccess(.audio)
            guard let self, self.microphoneRequestID == requestID else { return }
            guard self.phase == .connected, self.localSeat?.allowOpenMicrophone == true, denial == nil else {
                self.microphoneRequestID = nil
                if let denial, self.phase == .connected { self.showMessage(denial) }
                return
            }
            self.devices.openLocalMicrophone { [weak self] result in
                DispatchQueue.main.async {
                    guard let self, self.microphoneRequestID == requestID else { return }
                    self.microphoneRequestID = nil
                    if self.phase == .connected, case .failure(let error) = result {
                        self.showMessage(self.formatSDKError(error))
                    }
                }
            }
        }
    }

    private func stopSeatMedia() {
        cameraRequestID = nil
        microphoneRequestID = nil
        devices.closeLocalCamera()
        devices.closeLocalMicrophone()
        idleTimer.restore()
        updateSeatVideo(nil)
    }

    override func willMove(toParent parent: UIViewController?) {
        if parent == nil { leaveChannel() }
        super.willMove(toParent: parent)
    }

    private func leaveChannel(_ reason: String? = nil) {
        guard let player else { return }
        subscriptions.removeAll()
        if phase == .sending || phase == .waiting { guest?.cancelApplication(completion: nil) }
        if phase == .connected || phase == .accepted { guest?.disConnect(completion: nil) }
        if phase == .connected || phase == .leaving { stopSeatMedia() }
        player.leaveChannel()
        self.player = nil
        guest = nil
        seats = nil
        liveID = nil
        updatePhase(.idle, reason)
    }

    // MARK: - Seat UI

    private func updateSeatVideo(_ videoView: UIView?) {
        if let videoView {
            addVideoView(videoView)
        } else {
            removeVideoView()
        }
        setVideoAreaVisible(videoView != nil)
    }

    private func refreshDeviceButtons() {
        let state = devices.state.value
        showCaptureControls(
            visible: phase == .connected, microphoneOn: state.microphoneStatus == .on,
            cameraOn: state.cameraStatus == .on)
        let seat = localSeat
        microphoneButton.isEnabled = seat?.allowOpenMicrophone == true && microphoneRequestID == nil
        cameraButton.isEnabled = seat?.allowOpenCamera == true && cameraRequestID == nil
    }

    private func formatSDKError(_ error: ErrorInfo) -> String {
        localize("LiveAPI.CoGuest.Failed", error.code, error.message)
    }

    private func updatePhase(_ next: Phase, _ message: String? = nil) {
        phase = next
        liveIDField.isHidden = next != .idle
        showMessage(next == .waiting && message == nil ? localize("LiveAPI.CoGuest.Waiting") : message)
        setButtonState(
            coGuestButton, titleKey: "LiveAPI.CoGuest.\(next.rawValue)",
            enabled: [.idle, .ready, .waiting, .connected].contains(next))
        refreshDeviceButtons()
    }
}
