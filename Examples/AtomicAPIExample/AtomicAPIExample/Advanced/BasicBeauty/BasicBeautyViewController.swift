import AtomicXCore
import Combine
import UIKit

/// Adjust the three basic beauty levels and restore the original values on exit.
final class BasicBeautyViewController: CameraPreviewViewController {
    private let beauty = BaseBeautyStore.shared
    private let initialBeauty = BaseBeautyStore.shared.state.value
    private var beautySubscription: AnyCancellable?

    private let smoothSlider = LabeledSliderView(
        title: localize("LiveAPI.BasicBeauty.Smooth"), range: 0...9, identifier: "basicBeauty.smooth")
    private let whitenessSlider = LabeledSliderView(
        title: localize("LiveAPI.BasicBeauty.Whiteness"), range: 0...9, identifier: "basicBeauty.whiteness")
    private let ruddySlider = LabeledSliderView(
        title: localize("LiveAPI.BasicBeauty.Ruddy"), range: 0...9, identifier: "basicBeauty.ruddy")
    private let resetButton = UIButton(type: .system)

    override func didBindPreview() {
        super.didBindPreview()
        beautySubscription = beauty.state.subscribe()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self else { return }
                self.refreshBeautyControls(state, enabled: self.isPreviewReady)
            }
    }

    override func previewReadinessDidChange(_ ready: Bool) {
        refreshBeautyControls(beauty.state.value, enabled: ready)
    }

    private func refreshBeautyControls(_ state: BaseBeautyState, enabled: Bool) {
        smoothSlider.showValue(Int(state.smoothLevel.rounded()), enabled: enabled)
        whitenessSlider.showValue(Int(state.whitenessLevel.rounded()), enabled: enabled)
        ruddySlider.showValue(Int(state.ruddyLevel.rounded()), enabled: enabled)
        resetButton.isHidden = !enabled
    }

    override func willStopPreview() {
        beautySubscription = nil
        beauty.setSmoothLevel(smoothLevel: initialBeauty.smoothLevel)
        beauty.setWhitenessLevel(whitenessLevel: initialBeauty.whitenessLevel)
        beauty.setRuddyLevel(ruddyLevel: initialBeauty.ruddyLevel)
    }

    override func setupControls() {
        title = localize("LiveAPI.Home.BasicBeauty.Title")
        smoothSlider.onValueChanged = { [weak self] in self?.beauty.setSmoothLevel(smoothLevel: Float($0)) }
        whitenessSlider.onValueChanged = { [weak self] in self?.beauty.setWhitenessLevel(whitenessLevel: Float($0)) }
        ruddySlider.onValueChanged = { [weak self] in self?.beauty.setRuddyLevel(ruddyLevel: Float($0)) }

        previewRetryButton.accessibilityIdentifier = "basicBeauty.retry"
        let actions = UIStackView(videoButtons: [resetButton, previewRetryButton])
        setButtonState(resetButton, titleKey: "LiveAPI.BasicBeauty.Reset")
        resetButton.accessibilityIdentifier = "basicBeauty.reset"
        resetButton.addAction(UIAction { [weak self] _ in self?.beauty.reset() }, for: .touchUpInside)
        refreshBeautyControls(initialBeauty, enabled: false)
        let controls = [smoothSlider, whitenessSlider, ruddySlider, message, actions]
        setupVideoLayout(controls: controls, maxHeight: 0.65)
    }
}
