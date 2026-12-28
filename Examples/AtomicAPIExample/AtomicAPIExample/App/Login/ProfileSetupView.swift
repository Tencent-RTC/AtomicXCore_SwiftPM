import SnapKit
import UIKit

final class ProfileSetupView: UIView {
    let nicknameField = UITextField()
    let randomNicknameButton = UIButton(type: .system)
    let submitButton = UIButton(type: .system)
    let avatarView = UIImageView()
    let avatarButtons: [UIButton]
    private let errorLabel = UILabel()
    private let avatarPictures: [UIImageView]
    private let avatarScroll = UIScrollView()

    init(avatarCount: Int) {
        avatarButtons = (0..<avatarCount).map { _ in UIButton(type: .system) }
        avatarPictures = (0..<avatarCount).map { _ in UIImageView() }
        super.init(frame: .zero)
        overrideUserInterfaceStyle = .light
        backgroundColor = .systemBackground
        tintColor = .systemBlue
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        scroll.accessibilityIdentifier = "profile.scroll"
        addSubview(scroll)
        scroll.snp.makeConstraints {
            $0.top.leading.trailing.equalTo(safeAreaLayoutGuide)
            $0.bottom.equalTo(keyboardLayoutGuide.snp.top)
        }
        let container = UIView()
        scroll.addSubview(container)
        container.snp.makeConstraints {
            $0.edges.equalTo(scroll.contentLayoutGuide)
            $0.width.equalTo(scroll.frameLayoutGuide)
        }
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 18
        container.addSubview(stack)
        stack.snp.makeConstraints {
            $0.top.equalToSuperview().offset(40)
            $0.bottom.equalToSuperview().inset(28)
            $0.centerX.equalToSuperview()
            $0.leading.greaterThanOrEqualToSuperview().offset(24)
            $0.trailing.lessThanOrEqualToSuperview().inset(24)
            $0.width.equalToSuperview().offset(-48).priority(.high)
            $0.width.lessThanOrEqualTo(520)
        }
        let heading = label("LiveAPI.Profile.Heading", style: .title1, color: .label)
        heading.font = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: 28, weight: .bold))
        let subtitle = label("LiveAPI.Profile.Subtitle", style: .body, color: .secondaryLabel)
        stack.addArrangedSubview(heading)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(30, after: subtitle)

        let avatarContainer = UIView()
        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 60
        avatarView.layer.borderColor = UIColor.systemBlue.cgColor
        avatarView.layer.borderWidth = 3
        avatarView.backgroundColor = .tertiarySystemFill
        avatarView.tintColor = .secondaryLabel
        avatarView.image = UIImage(systemName: "person.crop.circle.fill")
        avatarView.isAccessibilityElement = true
        avatarView.accessibilityLabel = localize("LiveAPI.Profile.Avatar")
        avatarView.accessibilityIdentifier = "profile.avatar"
        avatarContainer.addSubview(avatarView)
        avatarView.snp.makeConstraints {
            $0.centerX.top.bottom.equalToSuperview()
            $0.size.equalTo(120)
        }
        stack.addArrangedSubview(avatarContainer)
        stack.setCustomSpacing(26, after: avatarContainer)

        avatarScroll.accessibilityIdentifier = "profile.avatars"
        avatarScroll.showsHorizontalScrollIndicator = true
        avatarScroll.accessibilityHint = localize("LiveAPI.Profile.AvatarHint")
        let options = UIStackView()
        options.axis = .horizontal
        options.spacing = 14
        avatarScroll.addSubview(options)
        options.snp.makeConstraints {
            $0.edges.equalTo(avatarScroll.contentLayoutGuide).inset(UIEdgeInsets(top: 2, left: 2, bottom: 8, right: 2))
            $0.height.equalTo(avatarScroll.frameLayoutGuide).offset(-10)
        }
        for (index, button) in avatarButtons.enumerated() {
            button.accessibilityIdentifier = "profile.avatar.\(index + 1)"
            button.accessibilityLabel = localize("LiveAPI.Profile.AvatarOption", index + 1)
            button.accessibilityHint = localize("LiveAPI.Profile.AvatarHint")
            button.layer.cornerRadius = 27
            button.layer.borderWidth = 2
            button.layer.borderColor = UIColor.clear.cgColor
            button.snp.makeConstraints { $0.size.equalTo(54) }
            let picture = avatarPictures[index]
            picture.image = UIImage(systemName: "person.crop.circle.fill")
            picture.tintColor = .secondaryLabel
            picture.backgroundColor = .tertiarySystemFill
            picture.contentMode = .scaleAspectFill
            picture.clipsToBounds = true
            picture.layer.cornerRadius = 24
            picture.isAccessibilityElement = false
            picture.isUserInteractionEnabled = false
            button.addSubview(picture)
            picture.snp.makeConstraints { $0.edges.equalToSuperview().inset(3) }
            options.addArrangedSubview(button)
        }
        avatarScroll.snp.makeConstraints { $0.height.equalTo(64) }
        stack.addArrangedSubview(avatarScroll)
        stack.setCustomSpacing(26, after: avatarScroll)

        nicknameField.borderStyle = .roundedRect
        nicknameField.font = .preferredFont(forTextStyle: .body)
        nicknameField.adjustsFontForContentSizeCategory = true
        nicknameField.placeholder = localize("LiveAPI.Profile.NicknamePlaceholder")
        nicknameField.accessibilityLabel = localize("LiveAPI.Profile.NicknameLabel")
        nicknameField.accessibilityIdentifier = "profile.nickname"
        nicknameField.textContentType = .nickname
        nicknameField.returnKeyType = .done
        nicknameField.clearButtonMode = .whileEditing
        nicknameField.snp.makeConstraints { $0.height.greaterThanOrEqualTo(52) }
        randomNicknameButton.setImage(UIImage(systemName: "dice.fill"), for: .normal)
        randomNicknameButton.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 24), forImageIn: .normal)
        randomNicknameButton.accessibilityLabel = localize("LiveAPI.Profile.RandomNickname")
        randomNicknameButton.accessibilityIdentifier = "profile.randomNickname"
        randomNicknameButton.snp.makeConstraints { $0.width.height.equalTo(44) }
        let nicknameRow = UIStackView(arrangedSubviews: [nicknameField, randomNicknameButton])
        nicknameRow.axis = .horizontal
        nicknameRow.alignment = .center
        nicknameRow.spacing = 10
        stack.addArrangedSubview(nicknameRow)
        stack.setCustomSpacing(22, after: nicknameRow)

        var configuration = UIButton.Configuration.filled()
        configuration.title = localize("LiveAPI.Profile.Complete")
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18)
        configuration.titleLineBreakMode = .byWordWrapping
        submitButton.configuration = configuration
        submitButton.titleLabel?.numberOfLines = 0
        submitButton.accessibilityIdentifier = "profile.submit"
        submitButton.setContentCompressionResistancePriority(.required, for: .vertical)
        submitButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(52) }
        stack.addArrangedSubview(submitButton)
        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0
        errorLabel.accessibilityIdentifier = "profile.error"
        errorLabel.isHidden = true
        stack.addArrangedSubview(errorLabel)
        updateButtonFont()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(avatarCount:)") }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            updateButtonFont()
        }
    }

    func setBusy(_ busy: Bool) {
        nicknameField.isEnabled = !busy
        randomNicknameButton.isEnabled = !busy
        avatarButtons.forEach { $0.isEnabled = !busy }
        submitButton.isEnabled = !busy
        submitButton.configuration?.showsActivityIndicator = busy
        submitButton.configuration?.title = localize(busy ? "LiveAPI.Profile.Saving" : "LiveAPI.Profile.Complete")
    }

    func selectAvatar(at selectedIndex: Int?, image: UIImage?) {
        avatarView.image = image ?? UIImage(systemName: "person.crop.circle.fill")
        for (index, button) in avatarButtons.enumerated() {
            let selected = index == selectedIndex
            button.isSelected = selected
            button.layer.borderColor = selected ? UIColor.systemBlue.cgColor : UIColor.clear.cgColor
            button.accessibilityTraits = selected ? [.button, .selected] : [.button]
        }
    }

    func setAvatarImage(_ image: UIImage, at index: Int) { avatarPictures[index].image = image }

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
