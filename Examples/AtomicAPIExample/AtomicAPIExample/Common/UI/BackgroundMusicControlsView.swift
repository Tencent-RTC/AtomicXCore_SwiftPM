import SnapKit
import UIKit

/// A track menu, a scrubber with elapsed and total time, and playback controls.
final class BackgroundMusicControlsView: UIStackView {
    enum Playback {
        case unavailable, idle, loading, playing, paused, stopping
    }

    enum Action {
        case changeTrack
        case play(trackIndex: Int)
        case pause, resume, stop
        case seek(Int)
        case volume(Int)
        case retry
    }

    var onAction: ((Action) -> Void)?

    private var selectedTrackIndex = 0
    private var playback = Playback.unavailable
    private let retryButton = UIButton(type: .system)
    private let trackButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let stopButton = UIButton(type: .system)
    private let volumeSlider = LabeledSliderView(
        title: localize("LiveAPI.BackgroundMusic.Volume"), range: 0...100, identifier: "backgroundMusic.volume")
    private let elapsedLabel = UILabel()
    private let durationLabel = UILabel()
    private let progressSlider = UISlider()
    private var positionBeforeDrag: Float?
    private lazy var progressRow = UIStackView(arrangedSubviews: [elapsedLabel, progressSlider, durationLabel])
    private lazy var playbackRow = UIStackView(videoButtons: [playButton, stopButton])

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        axis = .vertical
        spacing = 8

        retryButton.accessibilityIdentifier = "backgroundMusic.retry"
        retryButton.setTitle(localize("LiveAPI.Common.Retry"), for: .normal)
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(handleRetryButtonTap), for: .touchUpInside)
        let retryRow = UIStackView(videoButtons: [retryButton])
        addArrangedSubview(retryRow)
        setCustomSpacing(12, after: retryRow)

        trackButton.accessibilityIdentifier = "backgroundMusic.track"
        trackButton.showsMenuAsPrimaryAction = true
        addArrangedSubview(UIStackView(videoButtons: [trackButton]))
        trackButton.configuration?.imagePlacement = .trailing
        trackButton.configuration?.imagePadding = 8
        setupProgressRow()
        addArrangedSubview(progressRow)

        playButton.accessibilityIdentifier = "backgroundMusic.play"
        playButton.addTarget(self, action: #selector(handlePlaybackButtonTap), for: .touchUpInside)
        stopButton.accessibilityIdentifier = "backgroundMusic.stop"
        stopButton.setTitle(localize("LiveAPI.BackgroundMusic.Stop"), for: .normal)
        stopButton.addAction(UIAction { [weak self] _ in self?.onAction?(.stop) }, for: .touchUpInside)
        addArrangedSubview(playbackRow)
        volumeSlider.onValueChanged = { [weak self] in self?.onAction?(.volume($0)) }
        addArrangedSubview(volumeSlider)
        updateRowLayout()
        showPlayback(.unavailable, position: 0, duration: 0, volume: 60)
    }

    required init(coder: NSCoder) { fatalError("Use init(frame:)") }

    func showRetryButton() {
        retryButton.isHidden = false
    }

    @objc private func handleRetryButtonTap() {
        guard !retryButton.isHidden else { return }
        retryButton.isHidden = true
        onAction?(.retry)
    }

    func setTrackTitles(_ titles: [String]) {
        let actions = titles.enumerated().map { index, title in
            UIAction(title: title, state: index == selectedTrackIndex ? .on : .off) { [weak self] _ in
                guard let self, self.trackButton.isEnabled, self.selectedTrackIndex != index else { return }
                self.selectedTrackIndex = index
                self.setTrackTitles(titles)
                self.onAction?(.changeTrack)
            }
        }
        let selection = actions.first { $0.state == .on }
        let title = selection.map { localize("LiveAPI.BackgroundMusic.SelectedTrack", $0.title) }
        trackButton.setTitle(title ?? localize("LiveAPI.BackgroundMusic.Track"), for: .normal)
        trackButton.menu = UIMenu(children: actions)
    }

    func showPlayback(_ playback: Playback, position: Int, duration: Int, volume: Int) {
        self.playback = playback
        let titleKey: String
        switch playback {
        case .playing: titleKey = "LiveAPI.BackgroundMusic.Pause"
        case .paused: titleKey = "LiveAPI.BackgroundMusic.Resume"
        case .loading: titleKey = "LiveAPI.BackgroundMusic.Loading"
        case .stopping: titleKey = "LiveAPI.BackgroundMusic.Stopping"
        case .idle, .unavailable: titleKey = "LiveAPI.BackgroundMusic.Play"
        }
        let canSeek = playback == .playing || playback == .paused
        trackButton.isEnabled = playback != .unavailable
        playButton.setTitle(localize(titleKey), for: .normal)
        playButton.isEnabled = canSeek || playback == .idle
        stopButton.isEnabled = canSeek || playback == .loading
        showProgress(position: canSeek ? position : 0, duration: canSeek ? duration : 0)
        volumeSlider.showValue(volume, enabled: playback != .unavailable && playback != .stopping)
    }

    @objc private func handlePlaybackButtonTap() {
        switch playback {
        case .idle: onAction?(.play(trackIndex: selectedTrackIndex))
        case .playing: onAction?(.pause)
        case .paused: onAction?(.resume)
        default: break
        }
    }

    private func setupProgressRow() {
        progressSlider.accessibilityIdentifier = "backgroundMusic.progress"
        progressSlider.accessibilityLabel = localize("LiveAPI.BackgroundMusic.Progress")
        progressSlider.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
        progressSlider.addTarget(self, action: #selector(beginSeeking), for: .touchDown)
        progressSlider.addTarget(self, action: #selector(handleProgressChange), for: .valueChanged)
        progressSlider.addTarget(self, action: #selector(finishSeeking), for: [.touchUpInside, .touchUpOutside])
        progressSlider.addTarget(self, action: #selector(cancelSeeking), for: .touchCancel)

        elapsedLabel.accessibilityIdentifier = "backgroundMusic.elapsed"
        durationLabel.accessibilityIdentifier = "backgroundMusic.duration"
        for label in [elapsedLabel, durationLabel] {
            label.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(
                for: .monospacedDigitSystemFont(ofSize: 13, weight: .regular))
            label.adjustsFontForContentSizeCategory = true
            label.isAccessibilityElement = false
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        durationLabel.textAlignment = .right
        progressRow.spacing = 8
    }

    private func showProgress(position: Int, duration: Int) {
        progressSlider.isEnabled = duration > 0
        if !progressSlider.isEnabled { positionBeforeDrag = nil }
        guard positionBeforeDrag == nil else { return }
        progressSlider.maximumValue = Float(max(1, duration))
        progressSlider.value = Float(max(0, min(position, duration)))
        durationLabel.text = playbackTime(duration)
        refreshElapsedTime()
    }

    private func playbackTime(_ milliseconds: Int) -> String {
        let seconds = max(0, milliseconds) / 1000
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func refreshElapsedTime() {
        let elapsed = playbackTime(Int(progressSlider.value.rounded()))
        elapsedLabel.text = elapsed
        progressSlider.accessibilityValue = localize(
            "LiveAPI.BackgroundMusic.ProgressValue", elapsed, durationLabel.text ?? "")
    }

    @objc private func beginSeeking() {
        positionBeforeDrag = progressSlider.value
    }

    @objc private func handleProgressChange() {
        guard progressSlider.isEnabled else { return }
        refreshElapsedTime()
        // VoiceOver adjusts the slider without a touch sequence.
        if positionBeforeDrag == nil { onAction?(.seek(Int(progressSlider.value.rounded()))) }
    }

    @objc private func finishSeeking() {
        guard positionBeforeDrag != nil else { return }
        positionBeforeDrag = nil
        onAction?(.seek(Int(progressSlider.value.rounded())))
    }

    @objc private func cancelSeeking() {
        guard let positionBeforeDrag else { return }
        self.positionBeforeDrag = nil
        progressSlider.value = positionBeforeDrag
        refreshElapsedTime()
    }

    private func updateRowLayout() {
        let category = traitCollection.preferredContentSizeCategory
        trackButton.configuration?.image = category.isAccessibilityCategory ? nil : UIImage(systemName: "chevron.down")
        progressRow.axis = category.isAccessibilityCategory ? .vertical : .horizontal
        playbackRow.updateVideoButtonLayout(for: category)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            updateRowLayout()
        }
    }
}
