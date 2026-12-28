import SnapKit
import UIKit

/// Display the catalog and report the selected gift ID. The controller owns the SDK state.
final class GiftPanelView: UIStackView {
    struct Item: Equatable {
        let id: String
        let title: String
    }

    struct Category: Equatable {
        let name: String
        let items: [Item]
    }

    var onSend: ((String) -> Void)?
    var onRetry: (() -> Void)?
    var onMessage: ((String?) -> Void)?

    private let giftButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .system)
    private let retryButton = UIButton(type: .system)
    private var categories: [Category] = []
    private var selectedID: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        axis = .vertical
        spacing = 12
        for button in [giftButton, sendButton, retryButton] {
            button.configuration = .filled()
            button.titleLabel?.numberOfLines = 0
            button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
            addArrangedSubview(button)
        }
        giftButton.accessibilityIdentifier = "gift.select"
        giftButton.accessibilityHint = localize("LiveAPI.Gift.Select")
        giftButton.configuration = .tinted()
        giftButton.configuration?.image = UIImage(systemName: "chevron.down")
        giftButton.configuration?.imagePlacement = .trailing
        giftButton.configuration?.imagePadding = 8
        giftButton.showsMenuAsPrimaryAction = true

        sendButton.accessibilityIdentifier = "gift.send"
        sendButton.addAction(
            UIAction { [weak self] _ in
                guard let self, self.sendButton.isEnabled, let id = self.selectedID else { return }
                self.onSend?(id)
            }, for: .touchUpInside)
        retryButton.accessibilityIdentifier = "gift.retry"
        retryButton.configuration?.title = localize("LiveAPI.Common.Retry")
        retryButton.addAction(
            UIAction { [weak self] _ in
                guard let self, !self.retryButton.isHidden else { return }
                self.onRetry?()
            }, for: .touchUpInside)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func showNotice(_ message: String, canRetry: Bool = true) {
        giftButton.isHidden = true
        sendButton.isHidden = true
        sendButton.isEnabled = false
        retryButton.isHidden = !canRetry
        onMessage?(message)
    }

    func showCatalog(_ categories: [Category], isSending: Bool) {
        setSending(isSending)
        guard giftButton.isHidden || self.categories != categories else { return }
        self.categories = categories
        let items = categories.flatMap(\.items)
        guard let selected = items.first(where: { $0.id == selectedID }) ?? items.first else {
            return showNotice(localize("LiveAPI.Gift.Empty"), canRetry: !isSending)
        }
        if giftButton.isHidden { onMessage?(nil) }
        retryButton.isHidden = true
        giftButton.isHidden = false
        sendButton.isHidden = false
        selectGift(selected)
    }

    private func selectGift(_ selected: Item) {
        selectedID = selected.id
        giftButton.configuration?.title = selected.title
        let groups = categories.filter { !$0.items.isEmpty }.map { category in
            let actions = category.items.map { item in
                UIAction(title: item.title, state: item.id == selected.id ? .on : .off) { [weak self] _ in
                    guard let self, self.giftButton.isEnabled, !self.giftButton.isHidden else { return }
                    guard self.categories.contains(where: { $0.items.contains(item) }) else { return }
                    self.onMessage?(nil)
                    self.selectGift(item)
                }
            }
            return UIMenu(title: category.name, options: .displayInline, children: actions)
        }
        giftButton.menu = UIMenu(children: groups)
    }

    func setSending(_ sending: Bool) {
        giftButton.isEnabled = !sending
        sendButton.isEnabled = !sending
        sendButton.configuration?.title = localize(sending ? "LiveAPI.Gift.Sending" : "LiveAPI.Gift.Send")
    }

    func resetCatalog() {
        categories = []
        selectedID = nil
        giftButton.menu = nil
    }
}
