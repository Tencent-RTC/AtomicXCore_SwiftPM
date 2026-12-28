import AtomicXCore
import Combine
import UIKit

final class LikeViewController: LiveChannelViewController {
    private let totalLabel = UILabel()
    private let likeButton = UIButton(type: .system)
    private let latestSenderLabel = UILabel()
    private var likeStore: LikeStore?
    private var subscriptions = Set<AnyCancellable>()

    // The SDK limits the send command across rooms. Only the deadline survives a room change.
    private static var nextSendTime = DispatchTime.now()
    private var pendingLikes: UInt = 0
    private var scheduledSend: DispatchWorkItem?
    private var isSending = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localize("LiveAPI.Home.Like.Title")
        configureChannelLabel(totalLabel, identifier: "like.total", style: .title1)
        configureChannelLabel(latestSenderLabel, identifier: "like.latest", style: .subheadline)
        latestSenderLabel.textColor = .secondaryLabel
        configureChannelButton(likeButton, identifier: "like.send", action: #selector(handleLikeButtonTap))
        likeButton.configuration?.image = UIImage(systemName: "heart.fill")
        likeButton.configuration?.imagePadding = 8
        refreshLikeButton()
        setupChannelLayout(identifier: "like", controls: [totalLabel, likeButton, latestSenderLabel])
    }

    override func didJoinChannel(liveID: String) {
        let store = LikeStore.create(liveID: liveID)
        likeStore = store
        store.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] state in
            self?.totalLabel.text = localize("LiveAPI.Like.Total", state.totalLikeCount.formatted())
        }.store(in: &subscriptions)

        store.likeEventPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
            guard case .onReceiveLikesMessage(let roomID, _, let sender) = event, roomID == liveID else { return }
            let name = sender.userName.isEmpty ? sender.userID : sender.userName
            self?.latestSenderLabel.text =
                name.isEmpty
                ? localize("LiveAPI.Like.ReceivedUnknown")
                : localize("LiveAPI.Like.Received", name)
        }.store(in: &subscriptions)
    }

    @objc private func handleLikeButtonTap() {
        guard likeStore != nil else { return }
        pendingLikes += 1
        sendPendingLikesIfReady()
    }

    private func sendPendingLikesIfReady() {
        defer { refreshLikeButton() }
        guard let likeStore, pendingLikes > 0, !isSending, scheduledSend == nil else { return }
        if Self.nextSendTime > .now() {
            let work = DispatchWorkItem { [weak self] in
                self?.scheduledSend = nil
                self?.sendPendingLikesIfReady()
            }
            scheduledSend = work
            DispatchQueue.main.asyncAfter(deadline: Self.nextSendTime, execute: work)
            return
        }

        let count = pendingLikes
        pendingLikes = 0
        isSending = true
        Self.nextSendTime = .now() + .seconds(6)
        likeStore.sendLike(count: count) { [weak self, weak likeStore] result in
            DispatchQueue.main.async {
                guard let self, let likeStore, self.likeStore === likeStore else { return }
                self.isSending = false
                switch result {
                case .success: self.showMessage(nil)
                case .failure(let error):
                    self.showMessage(localize("LiveAPI.Like.SendFailed", error.code, error.message))
                }
                self.sendPendingLikesIfReady()
            }
        }
    }

    override func willLeaveChannel() {
        scheduledSend?.cancel()
        scheduledSend = nil
        pendingLikes = 0
        isSending = false
        subscriptions.removeAll()
        likeStore = nil
        totalLabel.text = nil
        latestSenderLabel.text = nil
        refreshLikeButton()
    }

    private func refreshLikeButton() {
        likeButton.configuration?.showsActivityIndicator = isSending
        likeButton.configuration?.title =
            pendingLikes > 0
            ? localize("LiveAPI.Like.Pending", pendingLikes.formatted())
            : localize("LiveAPI.Like.Send")
    }
}
