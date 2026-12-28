import AtomicXCore
import Combine
import UIKit

/// Join the room for text comments without starting video playback.
final class BarrageViewController: LiveChannelViewController {
    private let panel = CommentPanelView()
    private var barrage: BarrageStore?
    private var audience: LiveAudienceStore?
    private var subscriptions = Set<AnyCancellable>()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localize("LiveAPI.Home.Barrage.Title")
        setupChannelLayout(identifier: "barrage", controls: [panel], list: panel.table)
        panel.onSend = { [weak self] in self?.sendComment($0) }
        panel.onMessage = { [weak self] in self?.showMessage($0) }
    }

    override func didJoinChannel(liveID: String) {
        let barrage = BarrageStore.create(liveID: liveID)
        let audience = LiveAudienceStore.create(liveID: liveID)
        self.barrage = barrage
        self.audience = audience
        panel.showRoom(muted: isMuted)

        barrage.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] state in
            guard let self else { return }
            let comments = state.messageList.filter {
                $0.messageType == .text && ($0.liveID.isEmpty || $0.liveID == liveID)
            }.suffix(100).map { message in
                let sender = message.sender
                let name = sender.userName.isEmpty ? sender.userID : sender.userName
                return CommentPanelView.Comment(name: name, text: message.textContent)
            }
            self.panel.showComments(comments)
            self.panel.setMuted(self.isMuted)
        }.store(in: &subscriptions)

        audience.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }
            self.panel.setMuted(self.isMuted)
        }.store(in: &subscriptions)
    }

    private var isMuted: Bool {
        let userID = LoginStore.shared.state.value.loginUserInfo?.userID
        return barrage?.state.value.isMessageDisable == true
            || audience?.state.value.messageBannedUserList.contains { $0.userID == userID } == true
    }

    private func sendComment(_ draft: String) {
        guard let barrage else { return }
        guard !isMuted else { return panel.setMuted(true) }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...200).contains(text.count) else { return showMessage(localize("LiveAPI.Barrage.InvalidText")) }

        panel.showSending()
        barrage.sendTextMessage(text: text, extensionInfo: nil) { [weak self, weak barrage] result in
            DispatchQueue.main.async {
                guard let self, let barrage, self.barrage === barrage else { return }
                switch result {
                case .success: self.panel.finishSending(draft)
                case .failure(let error):
                    self.panel.finishSending(
                        draft, error: localize("LiveAPI.Barrage.SendFailed", error.code, error.message))
                }
            }
        }
    }

    override func willLeaveChannel() {
        subscriptions.removeAll()
        barrage = nil
        audience = nil
        panel.resetComments()
    }
}
