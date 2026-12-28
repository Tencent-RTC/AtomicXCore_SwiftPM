import Combine
import SnapKit
import UIKit

/// A room input or status, followed by the actions available at this step.
final class HostInteractionView: UIStackView {
    let targetField = UITextField()
    private let status = UILabel()
    private let actionButton = UIButton(type: .system)
    private let alternativeButton = UIButton(type: .system)
    private lazy var actions = UIStackView(videoButtons: [actionButton, alternativeButton])
    private var countdown: AnyCancellable?

    init() {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 12
        targetField.accessibilityIdentifier = "coHost.target"
        targetField.placeholder = localize("LiveAPI.CoHost.Target")
        targetField.accessibilityLabel = targetField.placeholder
        targetField.borderStyle = .roundedRect
        targetField.autocorrectionType = .no
        targetField.autocapitalizationType = .none
        targetField.keyboardType = .asciiCapable
        targetField.returnKeyType = .done
        targetField.addAction(UIAction { [weak self] _ in self?.endEditing(true) }, for: .editingDidEndOnExit)
        targetField.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        status.font = .preferredFont(forTextStyle: .body)
        status.adjustsFontForContentSizeCategory = true
        status.numberOfLines = 0
        status.textAlignment = .center
        status.accessibilityIdentifier = "coHost.status"
        addArrangedSubview(targetField)
        addArrangedSubview(status)
        addArrangedSubview(actions)
        actionButton.configuration = .filled()
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        actions.updateVideoButtonLayout(for: traitCollection.preferredContentSizeCategory)
    }

    func show(_ text: String?, action: UIAction? = nil, alternative: UIAction? = nil) {
        countdown = nil
        if text != nil { endEditing(true) }
        targetField.isHidden = text != nil
        status.text = text
        status.isHidden = text == nil
        actions.isHidden = action == nil
        for (button, item) in [(actionButton, action), (alternativeButton, alternative)] {
            button.isHidden = item == nil
            if let id = button.accessibilityIdentifier {
                button.removeAction(identifiedBy: .init(id), for: .touchUpInside)
            }
            if let item {
                button.setTitle(item.title, for: .normal)
                button.accessibilityIdentifier = item.identifier.rawValue
                button.addAction(item, for: .touchUpInside)
            }
        }
    }

    func showCountdown(until end: Date, action: UIAction) {
        show("", action: action)
        countdown = Timer.publish(every: 1, on: .main, in: .common).autoconnect().prepend(Date())
            .sink { [weak self] now in
                let seconds = max(0, Int(ceil(end.timeIntervalSince(now))))
                self?.status.text = localize("LiveAPI.Battle.Countdown", seconds / 60, seconds % 60)
            }
    }
}
