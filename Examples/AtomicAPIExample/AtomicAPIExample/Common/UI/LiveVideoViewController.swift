import SnapKit
import UIKit

/// Shared video layout, room ID input and optional capture controls.
class LiveVideoViewController: UIViewController {
    let videoContainer = UIView()
    let liveIDField = UITextField()
    let message = UILabel()
    private var secondaryActions: UIStackView?
    private var videoControlConstraints: [Constraint] = []
    lazy var microphoneButton = UIButton(type: .system)
    lazy var cameraButton = UIButton(type: .system)

    var memberSheet: LiveMemberListViewController? {
        presentedViewController as? LiveMemberListViewController
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        liveIDField.borderStyle = .roundedRect
        liveIDField.placeholder = localize("LiveAPI.Common.EnterLiveID")
        liveIDField.accessibilityLabel = localize("LiveAPI.Common.LiveID")
        liveIDField.autocorrectionType = .no
        liveIDField.autocapitalizationType = .none
        liveIDField.keyboardType = .asciiCapable
        liveIDField.returnKeyType = .done
        liveIDField.addAction(UIAction { [weak self] _ in self?.view.endEditing(true) }, for: .editingDidEndOnExit)
        setupControls()
    }

    func setupControls() {}

    func validatedLiveID() -> String? {
        let liveID = (liveIDField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if liveID.contains("?") {
            showMessage(localize("LiveAPI.Common.InvalidLiveIDQuestionMark"))
            return nil
        }
        guard !liveID.isEmpty, liveID.utf8.count <= 48 else {
            showMessage(localize("LiveAPI.Common.InvalidLiveID"))
            return nil
        }
        view.endEditing(true)
        liveIDField.text = liveID
        showMessage(nil)
        return liveID
    }

    func setReadOnlyLiveID(_ liveID: String, identifier: String) {
        liveIDField.text = liveID
        liveIDField.isEnabled = false
        liveIDField.accessibilityIdentifier = identifier
    }

    func bindButton(_ button: UIButton, identifier: String, onTap: Selector) {
        button.accessibilityIdentifier = identifier
        button.addTarget(self, action: onTap, for: .touchUpInside)
    }

    func setupVideoLayout(identifier: String, button: UIButton, onTap: Selector) {
        liveIDField.accessibilityIdentifier = identifier + ".liveID"
        button.addTarget(self, action: onTap, for: .touchUpInside)
        setupVideoLayout(button: button)
    }

    func setupVideoLayout(button: UIButton, secondaryButtons: [UIButton]) {
        let row = UIStackView(videoButtons: secondaryButtons)
        secondaryActions = row
        showSecondaryActions(false)
        setupVideoLayout(button: button, accessories: row)
    }

    func showSecondaryActions(_ visible: Bool) {
        secondaryActions?.spacing = visible ? 8 : 0
        secondaryActions?.isHidden = !visible
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        let category = traitCollection.preferredContentSizeCategory
        if previousTraitCollection?.preferredContentSizeCategory != category {
            secondaryActions?.updateVideoButtonLayout(for: category)
        }
    }

    func setButtonState(_ button: UIButton, titleKey: String, count: Int? = nil, enabled: Bool = true) {
        let title = count.map { localize(titleKey, $0) } ?? localize(titleKey)
        button.setTitle(title, for: .normal)
        button.isEnabled = enabled
    }

    func setSelectionMenu(_ button: UIButton, titleKey: String, placeholderKey: String, actions: [UIAction]) {
        let selected = actions.first { $0.state == .on }
        let title = selected.map { localize(titleKey, $0.title) } ?? localize(placeholderKey)
        button.setTitle(title, for: .normal)
        button.showsMenuAsPrimaryAction = true
        button.menu = UIMenu(children: actions)
    }

    func setSelectionMenu<Option: Equatable>(
        _ button: UIButton, titleKey: String, placeholderKey: String,
        selected: Option, options: [(Option, String)], onSelect: @escaping (Option) -> Void
    ) {
        let actions = options.map { value, key in
            UIAction(title: localize(key), state: value == selected ? .on : .off) { _ in onSelect(value) }
        }
        setSelectionMenu(button, titleKey: titleKey, placeholderKey: placeholderKey, actions: actions)
    }

    func showCaptureControls(visible: Bool, microphoneOn: Bool, cameraOn: Bool) {
        showSecondaryActions(visible)
        guard visible else { return }
        microphoneButton.setTitle(
            localize(microphoneOn ? "LiveAPI.Common.MicrophoneOff" : "LiveAPI.Common.MicrophoneOn"), for: .normal)
        cameraButton.setTitle(localize(cameraOn ? "LiveAPI.Common.CameraOff" : "LiveAPI.Common.CameraOn"), for: .normal)
    }

    func setupVideoLayout(button: UIButton, accessories: UIView? = nil) {
        button.configuration = .filled()
        button.titleLabel?.numberOfLines = 0
        liveIDField.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(48).priority(999) }
        setupVideoLayout(controls: [liveIDField, accessories, button, message].compactMap { $0 })
    }

    func setupVideoLayout(controls views: [UIView], maxHeight: CGFloat = 0.5, overlayControls: Bool = false) {
        view.backgroundColor = .systemBackground
        videoContainer.backgroundColor = .black
        videoContainer.clipsToBounds = true
        message.font = .preferredFont(forTextStyle: .footnote)
        message.adjustsFontForContentSizeCategory = true
        message.numberOfLines = 0
        message.textAlignment = .center
        message.textColor = .secondaryLabel
        message.isHidden = true

        let controls = UIStackView(arrangedSubviews: views)
        controls.axis = .vertical
        controls.spacing = 12
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        view.addSubview(videoContainer)
        view.addSubview(scroll)
        scroll.addSubview(controls)
        let safe = view.safeAreaLayoutGuide
        if overlayControls {
            let bar = UINavigationBarAppearance()
            bar.configureWithOpaqueBackground()
            bar.backgroundColor = .systemBackground
            navigationItem.standardAppearance = bar
            navigationItem.scrollEdgeAppearance = bar
            videoContainer.snp.makeConstraints { $0.edges.equalToSuperview() }
            let background = UIView()
            background.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.88)
            view.insertSubview(background, belowSubview: scroll)
            background.snp.makeConstraints { make in
                make.top.equalTo(scroll)
                make.leading.trailing.bottom.equalToSuperview()
            }
        } else {
            videoContainer.snp.makeConstraints { make in
                make.top.leading.trailing.equalTo(safe)
                make.bottom.equalTo(scroll.snp.top)
                make.height.greaterThanOrEqualTo(0)
                make.height.equalTo(0).priority(1)
            }
        }
        scroll.snp.makeConstraints { make in
            make.leading.trailing.equalTo(safe)
            make.bottom.lessThanOrEqualTo(view.keyboardLayoutGuide.snp.top)
            make.top.greaterThanOrEqualTo(safe.snp.top)
            make.height.equalTo(controls.snp.height).offset(32).priority(740)
            videoControlConstraints = [
                make.bottom.equalTo(view.keyboardLayoutGuide.snp.top).constraint,
                make.height.lessThanOrEqualTo(safe.snp.height).multipliedBy(maxHeight).constraint,
            ]
        }
        controls.snp.makeConstraints { make in
            make.edges.equalTo(scroll.contentLayoutGuide).inset(16)
            make.width.equalTo(scroll.frameLayoutGuide).offset(-32)
        }
    }

    /// Without video, let the controls start at the top of the page.
    func setVideoAreaVisible(_ visible: Bool) {
        videoContainer.isHidden = !visible
        for constraint in videoControlConstraints {
            if visible {
                constraint.activate()
            } else {
                constraint.deactivate()
            }
        }
    }

    func addVideoView(_ videoView: UIView) {
        videoContainer.addSubview(videoView)
        videoView.snp.makeConstraints { $0.edges.equalToSuperview() }
    }

    func removeVideoView() {
        for view in videoContainer.subviews { view.removeFromSuperview() }
    }

    func showMessage(_ text: String?) {
        if let memberSheet { return memberSheet.showMessage(text) }
        message.text = text
        message.isHidden = text == nil
        if let text { UIAccessibility.post(notification: .announcement, argument: text) }
    }

    func confirmExit(title: String, action: String, onConfirm: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localize("LiveAPI.Common.Continue"), style: .cancel))
        alert.addAction(UIAlertAction(title: action, style: .destructive) { _ in onConfirm() })
        present(alert, animated: true)
    }
}

extension LiveVideoViewController {
    /// A video panel readout. Each localized row separates its name and value with a tab.
    final class MetricsLabel: UILabel {
        var rows = "" {
            didSet {
                if rows != oldValue { alignMetricValues() }
            }
        }

        init(identifier: String) {
            super.init(frame: .zero)
            accessibilityIdentifier = identifier
            font = .preferredFont(forTextStyle: .body)
            adjustsFontForContentSizeCategory = true
            numberOfLines = 0
        }

        required init?(coder: NSCoder) { fatalError("Use init(identifier:)") }

        override func layoutSubviews() {
            alignMetricValues()
            super.layoutSubviews()
        }

        private func alignMetricValues() {
            let paragraph = NSMutableParagraphStyle()
            paragraph.tabStops = [NSTextTab(textAlignment: .right, location: max(0, bounds.width - 1))]
            paragraph.paragraphSpacing = 5
            let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let text = stacked ? rows.replacingOccurrences(of: "\t", with: "\u{2028}") : rows
            let formatted = NSAttributedString(string: text, attributes: [.paragraphStyle: paragraph])
            if attributedText != formatted { attributedText = formatted }
        }
    }
}

// Shared by the video page's secondary actions and the device controls.
extension UIStackView {
    convenience init(videoButtons: [UIButton]) {
        self.init(arrangedSubviews: videoButtons)
        for button in videoButtons {
            button.configuration = .tinted()
            button.titleLabel?.numberOfLines = 0
            button.setContentCompressionResistancePriority(.init(998), for: .vertical)
            button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        }
        spacing = 8
        updateVideoButtonLayout(for: traitCollection.preferredContentSizeCategory)
    }

    func updateVideoButtonLayout(for category: UIContentSizeCategory) {
        axis = category.isAccessibilityCategory ? .vertical : .horizontal
        distribution = category.isAccessibilityCategory ? .fill : .fillEqually
    }
}
