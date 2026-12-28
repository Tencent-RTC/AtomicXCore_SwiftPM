import AtomicXCore
import Combine
import SnapKit
import UIKit

/// Join a live channel for interaction without starting playback.
class LiveChannelViewController: UIViewController {
    private let liveIDField = UITextField()
    private let joinButton = UIButton(type: .system)
    private lazy var entry = UIStackView(arrangedSubviews: [liveIDField, joinButton])
    private let roomControls = UIStackView()
    private let message = UILabel()
    private var player: AtomicPlayer?
    private var roomEvents: AnyCancellable?

    var enterRoomTitle: String { localize("LiveAPI.Channel.Enter") }

    func didJoinChannel(liveID: String) {}
    func willLeaveChannel() {}

    final func configureChannelButton(_ button: UIButton, identifier: String, action: Selector) {
        button.accessibilityIdentifier = identifier
        button.configuration = .filled()
        button.titleLabel?.numberOfLines = 0
        button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    final func addHostEntry(title: String, identifier: String, action: Selector) {
        let button = UIButton(type: .system)
        configureChannelButton(button, identifier: identifier, action: action)
        button.configuration?.title = title
        let separator = UILabel()
        separator.font = .preferredFont(forTextStyle: .subheadline)
        separator.adjustsFontForContentSizeCategory = true
        separator.text = localize("LiveAPI.Channel.Or")
        separator.textAlignment = .center
        separator.textColor = .secondaryLabel
        entry.insertArrangedSubview(button, at: 0)
        entry.insertArrangedSubview(separator, at: 1)
    }

    final func configureChannelLabel(_ label: UILabel, identifier: String, style: UIFont.TextStyle) {
        label.accessibilityIdentifier = identifier
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
    }

    final func setupChannelLayout(identifier: String, controls: [UIView], list: UIView? = nil) {
        view.backgroundColor = .systemBackground
        liveIDField.accessibilityIdentifier = identifier + ".liveID"
        liveIDField.accessibilityLabel = localize("LiveAPI.Common.LiveID")
        liveIDField.placeholder = localize("LiveAPI.Common.EnterLiveID")
        liveIDField.borderStyle = .roundedRect
        liveIDField.font = .preferredFont(forTextStyle: .body)
        liveIDField.adjustsFontForContentSizeCategory = true
        liveIDField.autocorrectionType = .no
        liveIDField.autocapitalizationType = .none
        liveIDField.returnKeyType = .join
        liveIDField.addTarget(self, action: #selector(joinChannel), for: .editingDidEndOnExit)
        liveIDField.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        configureChannelButton(joinButton, identifier: identifier + ".join", action: #selector(joinChannel))

        configureChannelLabel(message, identifier: identifier + ".message", style: .subheadline)
        message.textAlignment = .natural
        message.textColor = .secondaryLabel
        controls.forEach(roomControls.addArrangedSubview)
        let form = UIStackView(arrangedSubviews: [entry, message, roomControls])
        for stack in [entry, roomControls, form] {
            stack.axis = .vertical
            stack.spacing = 12
        }
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .onDrag
        scroll.addSubview(form)
        let stack = UIStackView(arrangedSubviews: [list, scroll].compactMap { $0 })
        stack.axis = .vertical
        view.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(view.keyboardLayoutGuide.snp.top)
        }
        if list != nil {
            scroll.snp.makeConstraints { $0.height.equalTo(form.snp.height).offset(32).priority(249) }
        }
        form.snp.makeConstraints { make in
            make.edges.equalTo(scroll.contentLayoutGuide).inset(16)
            make.width.equalTo(scroll.frameLayoutGuide).offset(-32)
        }
        roomControls.isHidden = true
        refreshRoomEntry(isJoining: false)
    }

    @objc private func joinChannel() {
        guard player == nil, liveIDField.markedTextRange == nil else { return }
        let liveID = (liveIDField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !liveID.contains("?") else { return showMessage(localize("LiveAPI.Common.InvalidLiveIDQuestionMark")) }
        guard (1...48).contains(liveID.utf8.count) else { return showMessage(localize("LiveAPI.Common.InvalidLiveID")) }

        view.endEditing(true)
        liveIDField.text = liveID
        refreshRoomEntry(isJoining: true)
        let player = AtomicPlayer()
        self.player = player
        observeRoomEvents(player)
        player.joinChannel(liveID: liveID) { [weak self, weak player] result in
            DispatchQueue.main.async {
                guard let self, let player, self.player === player else { return }
                switch result {
                case .success:
                    self.entry.isHidden = true
                    self.roomControls.isHidden = false
                    self.didJoinChannel(liveID: liveID)
                case .failure(let error):
                    self.leaveChannel(localize("LiveAPI.Channel.JoinFailed", error.code, error.message))
                }
            }
        }
    }

    private func observeRoomEvents(_ player: AtomicPlayer) {
        roomEvents = player.playerEvent.receive(on: DispatchQueue.main).sink { [weak self] event in
            switch event {
            case .liveEnded(let reason):
                let key = reason == .ENDED_BY_HOST ? "LiveAPI.WatchLive.EndedByHost" : "LiveAPI.WatchLive.EndedByServer"
                self?.leaveChannel(localize(key))
            case .kickedOut(_, let message):
                self?.leaveChannel(message.isEmpty ? localize("LiveAPI.WatchLive.LeftRoom") : message)
            case .playerError(let code, let message):
                self?.leaveChannel(localize("LiveAPI.Channel.RoomError", code.rawValue, message))
            default: break
            }
        }
    }

    private func leaveChannel(_ reason: String? = nil) {
        guard let player else { return }
        roomEvents = nil
        willLeaveChannel()
        player.leaveChannel()
        self.player = nil
        entry.isHidden = false
        roomControls.isHidden = true
        refreshRoomEntry(isJoining: false, message: reason)
    }

    private func refreshRoomEntry(isJoining: Bool, message: String? = nil) {
        for case let control as UIControl in entry.arrangedSubviews {
            control.isEnabled = !isJoining
        }
        joinButton.configuration?.title = isJoining ? localize("LiveAPI.Channel.Joining") : enterRoomTitle
        showMessage(message)
    }

    final func showMessage(_ text: String?) {
        message.text = text
        message.isHidden = text == nil
        if let text { UIAccessibility.post(notification: .announcement, argument: text) }
    }

    final override func willMove(toParent parent: UIViewController?) {
        if parent == nil { leaveChannel() }
        super.willMove(toParent: parent)
    }
}
