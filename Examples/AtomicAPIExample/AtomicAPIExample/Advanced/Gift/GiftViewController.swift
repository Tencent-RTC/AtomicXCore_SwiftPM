import AtomicXCore
import Combine
import UIKit

final class GiftViewController: LiveChannelViewController {
    private let userID: String
    private let panel = GiftPanelView()
    private var giftStore: GiftStore?
    private var subscription: AnyCancellable?
    private var isSending = false

    init(userID: String) {
        self.userID = userID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:)") }

    override var enterRoomTitle: String { localize("LiveAPI.Gift.Join") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localize("LiveAPI.Home.Gift.Title")
        panel.onSend = { [weak self] id in self?.sendGift(id: id) }
        panel.onRetry = { [weak self] in self?.loadGiftCatalog() }
        panel.onMessage = { [weak self] message in self?.showMessage(message) }
        addHostEntry(
            title: localize("LiveAPI.Gift.Host"), identifier: "gift.host", action: #selector(startLiveForGifts))
        setupChannelLayout(identifier: "gift", controls: [panel])
    }

    private func makeGiftStore(liveID: String) -> GiftStore {
        let store = GiftStore.create(liveID: liveID)
        store.setLanguage(Bundle.main.preferredLocalizations.first == "zh-Hans" ? "zh-CN" : "en")
        return store
    }

    // MARK: - Viewer

    override func didJoinChannel(liveID: String) {
        giftStore = makeGiftStore(liveID: liveID)
        loadGiftCatalog()
    }

    private func loadGiftCatalog() {
        guard let giftStore, !isSending else { return }
        subscription = nil
        panel.showNotice(localize("LiveAPI.Gift.Loading"), canRetry: false)
        giftStore.refreshUsableGifts { [weak self, weak giftStore] result in
            DispatchQueue.main.async {
                guard let self, let giftStore, self.giftStore === giftStore else { return }
                switch result {
                case .success: self.observeGiftCatalog(giftStore)
                case .failure(let error):
                    self.panel.showNotice(localize("LiveAPI.Gift.CatalogFailed", error.code, error.message))
                }
            }
        }
    }

    private func observeGiftCatalog(_ store: GiftStore) {
        subscription = store.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] state in
            self?.refreshGiftMenu(state)
        }
    }

    private func refreshGiftMenu(_ state: GiftState) {
        guard state.isGiftEnabled else { return panel.showNotice(localize("LiveAPI.Gift.Disabled"), canRetry: false) }

        let categories = state.usableGifts.map { category in
            let items = category.giftList.filter { !$0.giftID.isEmpty }.map { gift in
                let title = localize("LiveAPI.Gift.Item", gift.displayName, gift.coins.formatted())
                return GiftPanelView.Item(id: gift.giftID, title: title)
            }
            return GiftPanelView.Category(name: category.name, items: items)
        }
        panel.showCatalog(categories, isSending: isSending)
    }

    private func sendGift(id: String) {
        guard let giftStore, !isSending else { return }
        let state = giftStore.state.value
        guard state.isGiftEnabled,
            let gift = state.usableGifts.flatMap(\.giftList).first(where: { $0.giftID == id })
        else { return refreshGiftMenu(state) }

        showMessage(nil)
        isSending = true
        panel.setSending(true)
        // Omitting receiver sends the gift to the host.
        giftStore.sendGift(giftID: gift.giftID, count: 1) { [weak self, weak giftStore] result in
            DispatchQueue.main.async {
                guard let self, let giftStore, self.giftStore === giftStore else { return }
                self.isSending = false
                let state = giftStore.state.value
                self.refreshGiftMenu(state)
                switch result {
                case .success:
                    guard state.isGiftEnabled else { return }
                    self.showMessage(localize("LiveAPI.Gift.Sent", gift.displayName))
                case .failure(let error):
                    self.showMessage(localize("LiveAPI.Gift.SendFailed", error.code, error.message))
                }
            }
        }
    }

    override func willLeaveChannel() {
        stopObservingGifts()
        isSending = false
        panel.resetCatalog()
    }

    // MARK: - Host

    @objc private func startLiveForGifts() {
        guard navigationController?.topViewController === self else { return }
        view.endEditing(true)
        let received = UILabel()
        configureChannelLabel(received, identifier: "gift.received", style: .body)
        let host = LiveHostViewController(userID: userID, content: received)
        host.title = localize("LiveAPI.Gift.HostTitle")
        host.onLiveStarted = { [weak self] liveID in self?.observeReceivedGifts(liveID: liveID, label: received) }
        host.onLiveStopping = { [weak self] in self?.stopObservingGifts() }
        navigationController?.pushViewController(host, animated: true)
    }

    private func observeReceivedGifts(liveID: String, label: UILabel) {
        let store = makeGiftStore(liveID: liveID)
        giftStore = store
        label.text = localize("LiveAPI.Gift.Waiting")
        subscription = store.giftEventPublisher.receive(on: DispatchQueue.main).sink { [userID] event in
            guard case .onReceiveGiftWithReceiver(let room, let gift, let count, let sender, let receiver) = event,
                room == liveID
            else { return }
            if let id = receiver?.userID, !id.isEmpty, id != userID { return }
            let name = sender.userName.isEmpty ? sender.userID : sender.userName
            label.text = localize(
                "LiveAPI.Gift.Received", name.isEmpty ? localize("LiveAPI.Gift.UnknownSender") : name,
                gift.displayName, count.formatted())
            UIAccessibility.post(notification: .announcement, argument: label.text)
        }
    }

    private func stopObservingGifts() {
        subscription = nil
        giftStore = nil
    }
}

extension Gift {
    fileprivate var displayName: String { name.isEmpty ? giftID : name }
}
