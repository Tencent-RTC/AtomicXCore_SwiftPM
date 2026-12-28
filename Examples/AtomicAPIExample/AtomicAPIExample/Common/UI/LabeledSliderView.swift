import SnapKit
import UIKit

/// A slider with a title and a numeric value. The caller supplies the localized title and integer range.
final class LabeledSliderView: UIStackView {
    private let slider = UISlider()
    private let valueLabel = UILabel()
    var onValueChanged: ((Int) -> Void)?

    init(title: String, range: ClosedRange<Int>, identifier: String) {
        super.init(frame: .zero)
        axis = .vertical

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.numberOfLines = 0
        for label in [titleLabel, valueLabel] {
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.adjustsFontForContentSizeCategory = true
            label.isAccessibilityElement = false
        }
        valueLabel.textColor = .secondaryLabel
        valueLabel.textAlignment = .right
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        let heading = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        heading.spacing = 8
        heading.alignment = .center
        addArrangedSubview(heading)

        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        slider.accessibilityIdentifier = identifier
        slider.accessibilityLabel = title
        slider.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
        slider.addTarget(self, action: #selector(handleSliderValueChange), for: .valueChanged)
        addArrangedSubview(slider)
    }

    required init(coder: NSCoder) { fatalError("Use init(title:range:identifier:)") }

    func showValue(_ value: Int, enabled: Bool = true) {
        slider.isEnabled = enabled
        if !slider.isTracking { slider.value = Float(value) }
        valueLabel.text = String(value)
        slider.accessibilityValue = valueLabel.text
    }

    @objc private func handleSliderValueChange() {
        guard slider.isEnabled else { return }
        onValueChanged?(Int(slider.value.rounded()))
    }
}
