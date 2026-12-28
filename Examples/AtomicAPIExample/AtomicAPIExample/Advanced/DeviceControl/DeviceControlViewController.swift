import AtomicXCore
import Combine
import UIKit

/// Open the local camera and microphone without publishing or joining a room.
final class DeviceControlViewController: CameraPreviewViewController {
    private let devices = DeviceStore.shared
    private let deviceControls = DeviceControlsView()
    private var deviceSubscription: AnyCancellable?
    private var microphonePermission: Task<Void, Never>?
    private var useFrontCameraOnReopen: Bool?

    override func didBindPreview() {
        observeDeviceState()
        deviceControls.setCaptureButton(.microphone, enabled: false)
        requestCameraPermission { [weak self] in
            self?.requestMicrophonePermission()
        }
    }

    private func observeDeviceState() {
        deviceSubscription = devices.state.subscribe()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self else { return }
                self.deviceControls.showDeviceSettings(
                    cameraOn: state.cameraStatus == .on,
                    microphoneOn: state.microphoneStatus == .on,
                    front: state.isFrontCamera,
                    canSwitch: self.findOtherCamera(in: state) != nil,
                    mirrored: self.isMirrorEnabled(in: state),
                    microphoneVolume: state.microphoneVolume,
                    speakerVolume: state.speakerVolume
                )
            }
    }

    // MARK: - Camera

    override func openCamera(completion: @escaping CompletionClosure) {
        let isFront = useFrontCameraOnReopen ?? devices.state.value.isFrontCamera
        devices.openLocalCamera(isFront: isFront, completion: completion)
    }

    override func closeCamera() {
        devices.closeLocalCamera()
    }

    override func updateCameraControls(enabled: Bool, error: String?) {
        deviceControls.setCaptureButton(.camera, enabled: enabled, error: error)
    }

    private func toggleCamera() {
        if devices.state.value.cameraStatus == .on {
            useFrontCameraOnReopen = devices.state.value.isFrontCamera
            restoreCameraSelection()
            closeCamera()
        } else {
            requestCameraPermission()
        }
    }

    private func isMirrorEnabled(in state: DeviceState) -> Bool {
        state.localMirrorType == .enable || (state.localMirrorType == .auto && state.isFrontCamera)
    }

    // MARK: - Microphone

    private func requestMicrophonePermission() {
        deviceControls.setCaptureButton(.microphone, enabled: false)
        microphonePermission = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let denial = await CapturePermission.requestDeviceAccess(.audio)
            guard let self, !Task.isCancelled else { return }
            if let denial {
                self.deviceControls.setCaptureButton(.microphone, enabled: true, error: denial)
            } else {
                self.openMicrophone()
            }
        }
    }

    private func openMicrophone() {
        devices.openLocalMicrophone { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.initialDeviceState != nil else { return }
                switch result {
                case .success:
                    self.deviceControls.setCaptureButton(.microphone, enabled: true)
                case .failure(let error):
                    let mic = localize("LiveAPI.Common.Microphone")
                    let message = localize("LiveAPI.StartLive.CaptureStartFailed", mic, error.code, error.message)
                    self.deviceControls.setCaptureButton(.microphone, enabled: true, error: message)
                }
            }
        }
    }

    private func toggleMicrophone() {
        if devices.state.value.microphoneStatus == .on {
            devices.closeLocalMicrophone()
        } else {
            requestMicrophonePermission()
        }
    }

    override func willStopPreview() {
        microphonePermission?.cancel()
        microphonePermission = nil
        deviceSubscription = nil
        devices.closeLocalMicrophone()
        guard let initialDeviceState else { return }
        devices.switchMirror(mirrorType: initialDeviceState.localMirrorType)
        devices.setMicrophoneVolume(initialDeviceState.microphoneVolume)
        devices.setSpeakerVolume(initialDeviceState.speakerVolume)
    }

    // MARK: - Controls and navigation

    override func setupControls() {
        title = localize("LiveAPI.Home.DeviceControl.Title")
        deviceControls.onAction = { [weak self] action in
            self?.handleDeviceControlChange(action)
        }
        deviceControls.onCaptureErrorChange = { [weak self] message in
            self?.showMessage(message)
        }
        setupVideoLayout(controls: [message, deviceControls], maxHeight: 0.65)
    }

    private func handleDeviceControlChange(_ action: DeviceControlsView.Action) {
        guard initialDeviceState != nil else { return }
        switch action {
        case .toggleCamera:
            toggleCamera()
        case .toggleMicrophone:
            toggleMicrophone()
        case .switchCamera:
            if let camera = findOtherCamera(in: devices.state.value) {
                devices.setCurrentCamera(camera)
            }
        case .toggleMirror:
            let mirrored = isMirrorEnabled(in: devices.state.value)
            devices.switchMirror(mirrorType: mirrored ? .disable : .enable)
        case .microphoneVolume(let value):
            devices.setMicrophoneVolume(value)
        case .speakerVolume(let value):
            devices.setSpeakerVolume(value)
        }
    }
}
