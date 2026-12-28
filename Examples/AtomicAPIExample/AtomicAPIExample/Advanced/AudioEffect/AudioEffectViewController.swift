import AtomicXCore
import Combine
import UIKit

/// Publish automatically, then adjust the host's voice and monitor it through headphones.
final class AudioEffectViewController: StartLiveViewController {
    private let audioEffect = AudioEffectStore.shared
    private let audioControls = AudioEffectControlsView()
    private let audioSession: AudioSessionObserver
    private var initialEffects: AudioEffectState?
    private var effectSubscriptions = Set<AnyCancellable>()
    private var isMonitoringRequested = false

    init(userID: String, audioSession: AudioSessionObserver = AudioSessionObserver()) {
        self.audioSession = audioSession
        super.init(userID: userID)
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:audioSession:)") }

    // MARK: - Ear monitoring

    private var canMonitor: Bool {
        initialEffects != nil && audioSession.isAudioAvailable && audioSession.hasHeadphones
            && DeviceStore.shared.state.value.microphoneStatus == .on
    }

    private func setEarMonitoring(_ enabled: Bool) {
        guard canMonitor else { return }
        isMonitoringRequested = enabled
        audioEffect.setVoiceEarMonitorEnable(enable: enabled)
        syncEarMonitoring()
    }

    private func syncEarMonitoring(deviceLost: Bool = false) {
        let state = audioEffect.state.value
        let available = canMonitor
        let cancelRequest = isMonitoringRequested && (!available || deviceLost)
        let lateEnable = !isMonitoringRequested && state.isEarMonitorOpened
        if initialEffects != nil && (cancelRequest || lateEnable) {
            isMonitoringRequested = false
            audioEffect.setVoiceEarMonitorEnable(enable: false)
        }
        audioControls.showMonitoring(
            enabled: available, isOn: isMonitoringRequested && state.isEarMonitorOpened,
            volume: state.earMonitorVolume, needsHeadphones: initialEffects != nil && !audioSession.hasHeadphones)
    }

    // MARK: - SDK subscriptions

    private func observeAudioEffects() {
        let effects = audioEffect.state.subscribe().receive(on: DispatchQueue.main)
        effects.removeDuplicates {
            $0.audioChangerType == $1.audioChangerType && $0.audioReverbType == $1.audioReverbType
        }.sink { [weak self] state in
            self?.refreshVoiceMenus(state)
        }.store(in: &effectSubscriptions)
        effects.sink { [weak self] _ in
            self?.syncEarMonitoring()
        }.store(in: &effectSubscriptions)

        DeviceStore.shared.state.subscribe().map(\.microphoneStatus).removeDuplicates()
            .receive(on: DispatchQueue.main).sink { [weak self] status in
                self?.syncEarMonitoring(deviceLost: status != .on)
            }.store(in: &effectSubscriptions)
    }

    // MARK: - Live callbacks

    override func didPreparePreview() {
        startLive()
    }

    override func didStartLive() {
        initialEffects = audioEffect.state.value
        observeAudioEffects()
        audioControls.setVoiceMenusEnabled(true)
        syncEarMonitoring()
    }

    override func stopLive(pushEnded: Bool = false) {
        effectSubscriptions.removeAll()
        // A failed start stays on this page. Keep listening for the end of any interruption.
        if !pushEnded || initialEffects != nil { audioSession.stopObserving() }
        if let initialEffects {
            audioEffect.setVoiceEarMonitorEnable(enable: false)
            audioEffect.setAudioChangerType(type: initialEffects.audioChangerType)
            audioEffect.setAudioReverbType(type: initialEffects.audioReverbType)
            audioEffect.setVoiceEarMonitorVolume(volume: initialEffects.earMonitorVolume)
            if initialEffects.isEarMonitorOpened && canMonitor {
                audioEffect.setVoiceEarMonitorEnable(enable: true)
            }
            self.initialEffects = nil
        }
        super.stopLive(pushEnded: pushEnded)
    }

    override func handleStartFailure(_ message: String) {
        showMessage(message)
        setButtonState(startLiveButton, titleKey: "LiveAPI.Common.Retry")
        startLiveButton.isHidden = false
    }

    // MARK: - Controls

    override func setupControls() {
        title = localize("LiveAPI.Home.AudioEffect.Title")
        audioSession.startObserving { [weak self] change in
            self?.syncEarMonitoring(deviceLost: change == .outputDisconnected)
        }
        audioControls.onMonitoringChange = { [weak self] in self?.setEarMonitoring($0) }
        audioControls.onVolumeChange = { [weak self] volume in
            guard let self, self.canMonitor, self.isMonitoringRequested else { return }
            guard self.audioEffect.state.value.isEarMonitorOpened else { return }
            self.audioEffect.setVoiceEarMonitorVolume(volume: volume)
        }
        refreshVoiceMenus(audioEffect.state.value)
        syncEarMonitoring()

        startLiveButton.isHidden = true
        bindButton(startLiveButton, identifier: "audioEffect.retry", onTap: #selector(retryStartLive))
        let retryRow = UIStackView(videoButtons: [startLiveButton])
        setupVideoLayout(controls: [message, retryRow, audioControls], maxHeight: 0.65, overlayControls: true)
    }

    private func refreshVoiceMenus(_ state: AudioEffectState) {
        setSelectionMenu(
            audioControls.changerButton, titleKey: "LiveAPI.AudioEffect.SelectedVoice",
            placeholderKey: "LiveAPI.AudioEffect.Voice", selected: state.audioChangerType,
            options: [
                (.none, "LiveAPI.AudioEffect.Original"),
                (.child, "LiveAPI.AudioEffect.Child"),
                (.littleGirl, "LiveAPI.AudioEffect.LittleGirl"),
                (.man, "LiveAPI.AudioEffect.Man"),
                (.ethereal, "LiveAPI.AudioEffect.Ethereal"),
            ]
        ) { [weak self] type in
            guard let self, self.initialEffects != nil else { return }
            self.audioEffect.setAudioChangerType(type: type)
        }

        setSelectionMenu(
            audioControls.reverbButton, titleKey: "LiveAPI.AudioEffect.SelectedReverb",
            placeholderKey: "LiveAPI.AudioEffect.Reverb", selected: state.audioReverbType,
            options: [
                (.none, "LiveAPI.AudioEffect.NoReverb"),
                (.ktv, "LiveAPI.AudioEffect.KTV"),
                (.metallic, "LiveAPI.AudioEffect.Metallic"),
                (.deep, "LiveAPI.AudioEffect.Deep"),
                (.loud, "LiveAPI.AudioEffect.Loud"),
            ]
        ) { [weak self] type in
            guard let self, self.initialEffects != nil else { return }
            self.audioEffect.setAudioReverbType(type: type)
        }
    }

    @objc private func retryStartLive() {
        guard !startLiveButton.isHidden else { return }
        startLiveButton.isHidden = true
        showMessage(nil)
        startPreview()
    }
}
