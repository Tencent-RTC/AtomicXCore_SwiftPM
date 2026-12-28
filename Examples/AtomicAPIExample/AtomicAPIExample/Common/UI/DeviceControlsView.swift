import UIKit

/// Camera and microphone controls for a video preview. The host handles permissions and device operations.
final class DeviceControlsView: UIStackView {
    enum CaptureDevice {
        case camera, microphone
    }

    enum Action {
        case toggleCamera, toggleMicrophone, switchCamera, toggleMirror
        case microphoneVolume(Int)
        case speakerVolume(Int)
    }

    var onAction: ((Action) -> Void)?
    var onCaptureErrorChange: ((String?) -> Void)?

    private let cameraButton = UIButton(type: .system)
    private let microphoneButton = UIButton(type: .system)
    private let switchCameraButton = UIButton(type: .system)
    private let mirrorButton = UIButton(type: .system)
    private lazy var captureRow = UIStackView(videoButtons: [cameraButton, microphoneButton])
    private lazy var cameraOptionsRow = UIStackView(videoButtons: [switchCameraButton, mirrorButton])
    private let microphoneVolume = LabeledSliderView(
        title: localize("LiveAPI.DeviceControl.MicrophoneVolume"), range: 0...100,
        identifier: "deviceControl.microphoneVolume")
    private let speakerVolume = LabeledSliderView(
        title: localize("LiveAPI.DeviceControl.SpeakerVolume"), range: 0...100,
        identifier: "deviceControl.speakerVolume")
    private var captureErrors = [CaptureDevice: String]()

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        axis = .vertical
        spacing = 12
        addArrangedSubview(captureRow)
        addArrangedSubview(cameraOptionsRow)
        addArrangedSubview(microphoneVolume)
        addArrangedSubview(speakerVolume)

        bindButton(cameraButton, identifier: "deviceControl.camera", action: .toggleCamera)
        bindButton(microphoneButton, identifier: "deviceControl.microphone", action: .toggleMicrophone)
        bindButton(switchCameraButton, identifier: "deviceControl.switchCamera", action: .switchCamera)
        bindButton(mirrorButton, identifier: "deviceControl.mirror", action: .toggleMirror)
        microphoneVolume.onValueChanged = { [weak self] in self?.onAction?(.microphoneVolume($0)) }
        speakerVolume.onValueChanged = { [weak self] in self?.onAction?(.speakerVolume($0)) }
    }

    required init(coder: NSCoder) { fatalError("Use init(frame:)") }

    private func bindButton(_ button: UIButton, identifier: String, action: Action) {
        button.accessibilityIdentifier = identifier
        button.addAction(
            UIAction { [weak self, weak button] _ in
                guard button?.isEnabled == true else { return }
                self?.onAction?(action)
            }, for: .touchUpInside)
    }

    func showDeviceSettings(
        cameraOn: Bool, microphoneOn: Bool, front: Bool, canSwitch: Bool, mirrored: Bool,
        microphoneVolume: Int, speakerVolume: Int
    ) {
        cameraButton.setTitle(localize(cameraOn ? "LiveAPI.Common.CameraOff" : "LiveAPI.Common.CameraOn"), for: .normal)
        microphoneButton.setTitle(
            localize(microphoneOn ? "LiveAPI.Common.MicrophoneOff" : "LiveAPI.Common.MicrophoneOn"), for: .normal)
        switchCameraButton.setTitle(
            localize(front ? "LiveAPI.DeviceControl.UseBackCamera" : "LiveAPI.DeviceControl.UseFrontCamera"),
            for: .normal)
        switchCameraButton.isEnabled = cameraOn && canSwitch
        mirrorButton.setTitle(
            localize(mirrored ? "LiveAPI.DeviceControl.MirrorOff" : "LiveAPI.DeviceControl.MirrorOn"), for: .normal)
        mirrorButton.isEnabled = cameraOn
        self.microphoneVolume.showValue(microphoneVolume, enabled: microphoneOn)
        self.speakerVolume.showValue(speakerVolume)
    }

    func setCaptureButton(_ device: CaptureDevice, enabled: Bool, error: String? = nil) {
        let button = device == .camera ? cameraButton : microphoneButton
        button.isEnabled = enabled
        guard captureErrors[device] != error else { return }
        captureErrors[device] = error
        let errors = [captureErrors[.camera], captureErrors[.microphone]].compactMap { $0 }
        onCaptureErrorChange?(errors.isEmpty ? nil : errors.joined(separator: "\n"))
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        let category = traitCollection.preferredContentSizeCategory
        if previousTraitCollection?.preferredContentSizeCategory != category {
            captureRow.updateVideoButtonLayout(for: category)
            cameraOptionsRow.updateVideoButtonLayout(for: category)
        }
    }
}
