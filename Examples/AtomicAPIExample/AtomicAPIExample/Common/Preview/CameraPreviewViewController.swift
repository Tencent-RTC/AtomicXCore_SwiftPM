import AtomicXCore
import Combine
import UIKit

/// A local preview only. The default camera is front-facing and no microphone is opened.
class CameraPreviewViewController: LiveVideoViewController {
    private(set) var initialDeviceState: DeviceState?
    private var cameraRequest: Task<Void, Never>?
    private var cameraSubscription: AnyCancellable?

    final var isPreviewReady: Bool { DeviceStore.shared.state.value.cameraStatus == .on }

    private(set) lazy var previewRetryButton: UIButton = {
        let button = UIButton(type: .system)
        setButtonState(button, titleKey: "LiveAPI.Common.Retry")
        button.addAction(UIAction { [weak self] _ in self?.requestCameraPermission() }, for: .touchUpInside)
        button.isHidden = true
        return button
    }()

    final override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard initialDeviceState == nil else { return }
        let preview = AtomicLiveView(viewType: .pushView)
        addVideoView(preview)
        startPreview(in: preview)
    }

    private func startPreview(in preview: AtomicLiveView) {
        initialDeviceState = DeviceStore.shared.state.value
        AtomicPusher.shared.setView(preview)
        didBindPreview()
    }

    /// Pages with their own capture controls can observe the full device state instead.
    func didBindPreview() {
        cameraSubscription = DeviceStore.shared.state.subscribe()
            .map { $0.cameraStatus == .on }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ready in
                guard let self else { return }
                self.previewRetryButton.isHidden = ready || self.cameraRequest != nil
                self.previewReadinessDidChange(ready)
            }
        requestCameraPermission()
    }

    func previewReadinessDidChange(_ ready: Bool) {}

    /// Run the next permission request after the camera prompt, even if access was denied.
    final func requestCameraPermission(then onResolved: (() -> Void)? = nil) {
        guard initialDeviceState != nil, cameraRequest == nil else { return }
        updateCameraControls(enabled: false, error: nil)
        cameraRequest = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let denial = await CapturePermission.requestDeviceAccess(.video)
            guard let self, !Task.isCancelled else { return }
            if let denial {
                self.finishCameraRequest(error: denial)
            } else {
                self.openCamera { [weak self] result in
                    DispatchQueue.main.async {
                        self?.handleCameraOpenResult(result)
                    }
                }
            }
            onResolved?()
        }
    }

    func openCamera(completion: @escaping CompletionClosure) {
        DeviceStore.shared.openLocalCamera(isFront: true, completion: completion)
    }

    private func handleCameraOpenResult(_ result: Result<Void, ErrorInfo>) {
        switch result {
        case .success:
            finishCameraRequest(error: nil)
        case .failure(let error):
            let camera = localize("LiveAPI.Common.Camera")
            finishCameraRequest(
                error: localize("LiveAPI.StartLive.CaptureStartFailed", camera, error.code, error.message))
        }
    }

    private func finishCameraRequest(error: String?) {
        guard initialDeviceState != nil else { return }
        cameraRequest = nil
        updateCameraControls(enabled: true, error: error)
    }

    func updateCameraControls(enabled: Bool, error: String?) {
        previewRetryButton.isHidden = !enabled || isPreviewReady
        showMessage(error)
    }

    // MARK: - Stop capture before releasing the preview

    func willStopPreview() {}

    final func findOtherCamera(in state: DeviceState) -> DeviceInfo? {
        let currentID = state.currentCamera.deviceId
        guard state.cameraStatus == .on, !currentID.isEmpty else { return nil }
        return state.cameraList.first { !$0.deviceId.isEmpty && $0.deviceId != currentID }
    }

    final func restoreCameraSelection() {
        let current = DeviceStore.shared.state.value
        guard let initial = initialDeviceState, current.cameraStatus == .on,
            current.isFrontCamera != initial.isFrontCamera
        else { return }
        // The SDK may leave the camera ID empty until the first selection.
        if !initial.currentCamera.deviceId.isEmpty {
            DeviceStore.shared.setCurrentCamera(initial.currentCamera)
        } else if let other = findOtherCamera(in: current) {
            DeviceStore.shared.setCurrentCamera(other)
        }
    }

    func closeCamera() {
        DeviceStore.shared.closeLocalCamera()
    }

    private func stopPreview() {
        guard initialDeviceState != nil else { return }
        cameraRequest?.cancel()
        cameraRequest = nil
        cameraSubscription = nil
        willStopPreview()
        restoreCameraSelection()
        closeCamera()
        AtomicPusher.shared.release()
        removeVideoView()
        initialDeviceState = nil
    }

    final override func willMove(toParent parent: UIViewController?) {
        if parent == nil { stopPreview() }
        super.willMove(toParent: parent)
    }
}
