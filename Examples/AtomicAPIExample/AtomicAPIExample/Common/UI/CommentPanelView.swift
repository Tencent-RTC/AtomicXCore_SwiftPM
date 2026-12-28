import SnapKit
import UIKit

/// The comment list and its composer fit into a channel page's shared layout.
final class CommentPanelView: UIStackView, UITableViewDataSource {
    struct Comment: Equatable {
        let name: String
        let text: String
    }

    let table = UITableView()
    var onSend: ((String) -> Void)?
    var onMessage: ((String?) -> Void)?

    private let emptyLabel = UILabel()
    private let input = UITextField()
    private let sendButton = UIButton(type: .system)
    private var comments: [Comment] = []
    private var isSending = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureCommentList()
        configureComposer()
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configureComposer() {
        axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        spacing = 8
        addArrangedSubview(input)
        addArrangedSubview(sendButton)
        input.borderStyle = .roundedRect
        input.font = .preferredFont(forTextStyle: .body)
        input.adjustsFontForContentSizeCategory = true
        input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        input.accessibilityIdentifier = "barrage.input"
        input.placeholder = localize("LiveAPI.Barrage.Input")
        input.accessibilityLabel = input.placeholder
        input.returnKeyType = .send
        sendButton.accessibilityIdentifier = "barrage.send"
        sendButton.configuration = .filled()
        sendButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        sendButton.addTarget(self, action: #selector(submitComment), for: .touchUpInside)
        input.addTarget(self, action: #selector(submitComment), for: .editingDidEndOnExit)

        for control in [input, sendButton] {
            control.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        }
    }

    private func configureCommentList() {
        table.isHidden = true
        table.accessibilityIdentifier = "barrage.comments"
        table.register(UITableViewCell.self, forCellReuseIdentifier: "comment")
        table.dataSource = self
        table.allowsSelection = false
        table.keyboardDismissMode = .onDrag
        emptyLabel.text = localize("LiveAPI.Barrage.Empty")
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.font = .preferredFont(forTextStyle: .body)
        emptyLabel.adjustsFontForContentSizeCategory = true
        table.backgroundView = emptyLabel
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
    }

    @objc private func submitComment() {
        guard sendButton.isEnabled, input.markedTextRange == nil else { return }
        onSend?(input.text ?? "")
    }

    func resetComments() {
        input.resignFirstResponder()
        input.text = nil
        isSending = false
        table.isHidden = true
        comments.removeAll()
    }

    func showRoom(muted: Bool) {
        table.isHidden = false
        emptyLabel.isHidden = false
        table.reloadData()
        sendButton.configuration?.title = localize("LiveAPI.Barrage.Send")
        input.isEnabled = true
        sendButton.isEnabled = true
        setMuted(muted)
    }

    func setMuted(_ muted: Bool) {
        let canComment = !muted
        guard input.isEnabled != canComment else { return }
        if muted { input.resignFirstResponder() }
        input.isEnabled = canComment
        sendButton.isEnabled = canComment && !isSending
        onMessage?(muted ? localize("LiveAPI.Barrage.Muted") : nil)
    }

    func showSending() {
        isSending = true
        sendButton.isEnabled = false
        sendButton.configuration?.title = localize("LiveAPI.Barrage.Sending")
        onMessage?(nil)
    }

    func finishSending(_ draft: String, error: String? = nil) {
        isSending = false
        sendButton.isEnabled = input.isEnabled
        sendButton.configuration?.title = localize("LiveAPI.Barrage.Send")
        if let error {
            onMessage?(error)
        } else {
            if input.text == draft { input.text = nil }
            UIAccessibility.post(notification: .announcement, argument: localize("LiveAPI.Barrage.Sent"))
        }
    }

    func showComments(_ items: [Comment]) {
        guard items != comments else { return }
        let atBottom = table.contentOffset.y + table.bounds.height >= table.contentSize.height - 1
        comments = items
        emptyLabel.isHidden = !items.isEmpty
        table.reloadData()
        if atBottom && items.count > 1 {
            table.scrollToRow(at: IndexPath(row: items.count - 1, section: 0), at: .bottom, animated: false)
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        comments.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "comment", for: indexPath)
        let comment = comments[indexPath.row]
        var content = UIListContentConfiguration.subtitleCell()
        content.text = comment.name
        content.textProperties.font = .preferredFont(forTextStyle: .subheadline)
        content.textProperties.color = .secondaryLabel
        content.secondaryText = comment.text
        content.secondaryTextProperties.color = .label
        content.secondaryTextProperties.font = .preferredFont(forTextStyle: .body)
        content.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = content
        return cell
    }
}
