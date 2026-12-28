import AtomicXCore
import Combine
import UIKit

final class AudienceManagementViewController: LiveHostViewController {
    private let audienceButton = UIButton(type: .system)
    private let latestEventLabel = UILabel()
    private var audienceStore: LiveAudienceStore?
    private var subscriptions = Set<AnyCancellable>()
    private var actionInProgress = false

    init(userID: String) {
        let controls = UIStackView(arrangedSubviews: [audienceButton, latestEventLabel])
        controls.axis = .vertical
        controls.spacing = 12
        super.init(userID: userID, content: controls)
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:)") }

    override func didStartLive() {
        super.didStartLive()
        let store = LiveAudienceStore.create(liveID: liveID)
        audienceStore = store

        // The SDK loads the initial list. Use events only for the latest activity.
        store.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] state in
            guard let self else { return }
            self.audienceButton.configuration?.title = localize(
                "LiveAPI.AudienceManagement.Count", state.audienceCount.formatted())
            self.memberSheet?.reloadMembers(actionsEnabled: !self.actionInProgress)
        }.store(in: &subscriptions)

        store.liveAudienceEventPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
            switch event {
            case .onAudienceJoined(let viewer): self?.showAudienceEvent(viewer, joined: true)
            case .onAudienceLeft(let viewer): self?.showAudienceEvent(viewer, joined: false)
            default: break
            }
        }.store(in: &subscriptions)
    }

    override func stopLive(pushEnded: Bool = false) {
        subscriptions.removeAll()
        audienceStore = nil
        actionInProgress = false
        super.stopLive(pushEnded: pushEnded)
    }

    // MARK: - Audience actions

    private func fetchAudienceList() {
        guard let audienceStore, !actionInProgress else { return }
        setActionInProgress(true)
        audienceStore.fetchAudienceList { [weak self] result in
            self?.handleAudienceActionResult(result)
        }
    }

    private func canManageViewer(_ userID: String) -> Bool {
        guard !actionInProgress, let audienceStore else { return false }
        return audienceStore.state.value.audienceList.contains { $0.userID == userID }
    }

    private func disableSendMessage(userID: String, isDisable: Bool) {
        guard let audienceStore, canManageViewer(userID) else { return }
        let isMuted = audienceStore.state.value.messageBannedUserList.contains { $0.userID == userID }
        guard isMuted != isDisable else { return }

        setActionInProgress(true)
        audienceStore.disableSendMessage(userID: userID, isDisable: isDisable) { [weak self] result in
            self?.handleAudienceActionResult(result)
        }
    }

    private func showKickConfirmation(for userID: String) {
        guard canManageViewer(userID) else { return }
        memberSheet?.confirmAudienceRemoval(userID: userID) { [weak self] in
            self?.kickUserOutOfRoom(userID: userID)
        }
    }

    private func kickUserOutOfRoom(userID: String) {
        guard let audienceStore, canManageViewer(userID) else { return }
        setActionInProgress(true)
        audienceStore.kickUserOutOfRoom(userID: userID) { [weak self] result in
            self?.handleAudienceActionResult(result)
        }
    }

    private func handleAudienceActionResult(_ result: Result<Void, ErrorInfo>) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.audienceStore != nil else { return }
            self.setActionInProgress(false)
            if case .failure(let error) = result {
                self.showMessage(localize("LiveAPI.AudienceManagement.Failed", error.code, error.message))
            }
        }
    }

    // MARK: - Audience controls

    override func setupControls() {
        super.setupControls()
        title = localize("LiveAPI.Home.AudienceManagement.Title")
        configureHostButton(audienceButton, identifier: "audience.list", onTap: #selector(showAudienceList))
        latestEventLabel.accessibilityIdentifier = "audience.latestEvent"
        latestEventLabel.font = .preferredFont(forTextStyle: .subheadline)
        latestEventLabel.adjustsFontForContentSizeCategory = true
        latestEventLabel.numberOfLines = 0
        latestEventLabel.textAlignment = .center
        latestEventLabel.isHidden = true
    }

    private func showAudienceEvent(_ viewer: LiveUserInfo, joined: Bool) {
        let name = viewer.userName.isEmpty ? viewer.userID : viewer.userName
        let key = joined ? "LiveAPI.AudienceManagement.Joined" : "LiveAPI.AudienceManagement.Left"
        latestEventLabel.text = localize(key, name)
        latestEventLabel.isHidden = false
    }

    @objc private func showAudienceList() {
        guard audienceStore != nil, !actionInProgress, presentedViewController == nil else { return }
        let sheet = LiveMemberListViewController.audience(
            rows: { [weak self] in
                guard let state = self?.audienceStore?.state.value else { return [] }
                let muted = Set(state.messageBannedUserList.map(\.userID))
                return state.audienceList.map { ($0.userID, $0.userName, muted.contains($0.userID)) }
            },
            onRefresh: { [weak self] in self?.fetchAudienceList() },
            onMute: { [weak self] userID, isDisable in
                self?.disableSendMessage(userID: userID, isDisable: isDisable)
            },
            onRemove: { [weak self] userID in self?.showKickConfirmation(for: userID) })
        sheet.present(from: self)
    }

    private func setActionInProgress(_ busy: Bool) {
        actionInProgress = busy
        audienceButton.isEnabled = !busy
        if busy { memberSheet?.showMessage(nil) }
        memberSheet?.reloadMembers(actionsEnabled: !busy)
    }
}
