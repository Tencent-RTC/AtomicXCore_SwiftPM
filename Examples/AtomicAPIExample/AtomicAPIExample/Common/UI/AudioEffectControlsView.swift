import SnapKit
import UIKit

/// The host supplies the two menus and confirms monitoring changes from SDK state.
final class AudioEffectControlsView: UIStackView {
    let changerButton = UIButton(type: .system)
    let reverbButton = UIButton(type: .system)
    private lazy var menus = UIStackView(videoButtons: [changerButton, reverbButton])
    private let monitorSwitch = UISwitch()
    private let headphonesHint = UILabel()
    private let volumeSlider = LabeledSliderView(
        title: localize("LiveAPI.AudioEffect.Volume"), range: 0...100, identifier: "audioEffect.volume")

    var onMonitoringChange: ((Bool) -> Void)?
    var onVolumeChange: ((Int) -> Void)? {
        get { volumeSlider.onValueChanged }
        set { volumeSlider.onValueChanged = newValue }
    }

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        axis = .vertical
        spacing = 8
        changerButton.accessibilityIdentifier = "audioEffect.changer"
        reverbButton.accessibilityIdentifier = "audioEffect.reverb"
        setVoiceMenusEnabled(false)
        addArrangedSubview(menus)
        addArrangedSubview(makeMonitoringRow())

        headphonesHint.text = localize("LiveAPI.AudioEffect.HeadphonesHint")
        headphonesHint.font = .preferredFont(forTextStyle: .footnote)
        headphonesHint.adjustsFontForContentSizeCategory = true
        headphonesHint.textColor = .secondaryLabel
        headphonesHint.numberOfLines = 0
        headphonesHint.accessibilityIdentifier = "audioEffect.headphonesHint"
        addArrangedSubview(headphonesHint)
        addArrangedSubview(volumeSlider)
    }

    required init(coder: NSCoder) { fatalError("Use init(frame:)") }

    private func makeMonitoringRow() -> UIControl {
        let row = UIControl()
        row.isAccessibilityElement = false
        let label = UILabel()
        label.text = localize("LiveAPI.AudioEffect.Monitor")
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.isAccessibilityElement = false
        row.addSubview(label)
        row.addSubview(monitorSwitch)
        row.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
        label.snp.makeConstraints { make in
            make.leading.top.bottom.equalToSuperview()
            make.trailing.equalTo(monitorSwitch.snp.leading).offset(-12)
        }
        monitorSwitch.snp.makeConstraints { make in
            make.trailing.centerY.equalToSuperview()
        }
        monitorSwitch.accessibilityIdentifier = "audioEffect.monitor"
        monitorSwitch.accessibilityLabel = label.text
        row.addAction(
            UIAction { [weak self] _ in
                guard let self, self.monitorSwitch.isEnabled else { return }
                self.onMonitoringChange?(!self.monitorSwitch.isOn)
            }, for: .touchUpInside)
        monitorSwitch.addAction(
            UIAction { [weak self] _ in
                guard let self, self.monitorSwitch.isEnabled else { return }
                self.onMonitoringChange?(self.monitorSwitch.isOn)
            }, for: .valueChanged)
        return row
    }

    func setVoiceMenusEnabled(_ enabled: Bool) {
        changerButton.isEnabled = enabled
        reverbButton.isEnabled = enabled
    }

    func showMonitoring(enabled: Bool, isOn: Bool, volume: Int, needsHeadphones: Bool) {
        monitorSwitch.isEnabled = enabled
        monitorSwitch.isOn = isOn
        headphonesHint.isHidden = !needsHeadphones
        volumeSlider.showValue(volume, enabled: enabled && isOn)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            menus.updateVideoButtonLayout(for: traitCollection.preferredContentSizeCategory)
        }
    }
}
