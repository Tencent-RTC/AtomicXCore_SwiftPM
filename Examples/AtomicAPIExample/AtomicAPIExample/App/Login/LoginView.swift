import SnapKit
import UIKit

final class LoginView: UIView {
    let userIDField = UITextField()
    let submitButton = UIButton(type: .system)
    private let scrollView = UIScrollView()
    private let errorLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        overrideUserInterfaceStyle = .light
        backgroundColor = .systemBackground
        tintColor = .systemBlue
        scrollView.keyboardDismissMode = .interactive
        scrollView.accessibilityIdentifier = "login.scroll"
        addSubview(scrollView)
        scrollView.snp.makeConstraints {
            $0.top.leading.trailing.equalTo(safeAreaLayoutGuide)
            $0.bottom.equalTo(keyboardLayoutGuide.snp.top)
        }
        let container = UIView()
        scrollView.addSubview(container)
        container.snp.makeConstraints {
            $0.edges.equalTo(scrollView.contentLayoutGuide)
            $0.width.equalTo(scrollView.frameLayoutGuide)
        }
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        container.addSubview(stack)
        stack.snp.makeConstraints {
            $0.top.equalToSuperview().offset(64)
            $0.bottom.equalToSuperview().inset(28)
            $0.centerX.equalToSuperview()
            $0.leading.greaterThanOrEqualToSuperview().offset(24)
            $0.trailing.lessThanOrEqualToSuperview().inset(24)
            $0.width.equalToSuperview().offset(-48).priority(.high)
            $0.width.lessThanOrEqualTo(520)
        }
        let heading = label("LiveAPI.Login.AppTitle", style: .largeTitle, color: .label)
        heading.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 30, weight: .bold))
        let subtitle = label("LiveAPI.Login.Subtitle", style: .body, color: .secondaryLabel)
        stack.addArrangedSubview(heading)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(52, after: subtitle)

        userIDField.borderStyle = .roundedRect
        userIDField.font = .preferredFont(forTextStyle: .body)
        userIDField.adjustsFontForContentSizeCategory = true
        userIDField.placeholder = localize("LiveAPI.Login.UserIDPlaceholder")
        userIDField.accessibilityLabel = localize("LiveAPI.Login.UserIDLabel")
        userIDField.accessibilityIdentifier = "login.userID"
        userIDField.autocapitalizationType = .none
        userIDField.autocorrectionType = .no
        userIDField.spellCheckingType = .no
        userIDField.textContentType = .username
        userIDField.returnKeyType = .go
        userIDField.clearButtonMode = .whileEditing
        userIDField.snp.makeConstraints { $0.height.greaterThanOrEqualTo(52) }
        stack.addArrangedSubview(userIDField)
        let hint = label("LiveAPI.Login.TestSignatureHint", style: .footnote, color: .secondaryLabel)
        stack.addArrangedSubview(hint)
        stack.setCustomSpacing(28, after: hint)

        var configuration = UIButton.Configuration.filled()
        configuration.title = localize("LiveAPI.Login.SignIn")
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18)
        configuration.titleLineBreakMode = .byWordWrapping
        submitButton.configuration = configuration
        submitButton.titleLabel?.numberOfLines = 0
        submitButton.accessibilityIdentifier = "login.submit"
        submitButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(52) }
        submitButton.setContentCompressionResistancePriority(.required, for: .vertical)
        stack.addArrangedSubview(submitButton)

        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0
        errorLabel.accessibilityIdentifier = "login.error"
        errorLabel.isHidden = true
        stack.addArrangedSubview(errorLabel)
        updateButtonFont()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            updateButtonFont()
        }
    }

    func setBusy(_ busy: Bool) {
        userIDField.isEnabled = !busy
        submitButton.isEnabled = !busy
        submitButton.configuration?.showsActivityIndicator = busy
        submitButton.configuration?.title = localize(busy ? "LiveAPI.Login.SigningIn" : "LiveAPI.Login.SignIn")
    }

    func showError(_ message: String?) {
        errorLabel.text = message
        errorLabel.isHidden = message == nil
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
    }

    private func updateButtonFont() {
        let font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        submitButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = font
            return attributes
        }
    }

    private func label(_ key: String, style: UIFont.TextStyle, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = localize(key)
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = color
        return label
    }
}
