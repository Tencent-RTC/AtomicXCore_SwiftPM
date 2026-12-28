import AtomicXCore
import Combine
import UIKit

/// Host a stream, approve guest requests and manage the connected seats.
final class HostCoGuestManagementViewController: StartLiveViewController {
    private var guest: CoGuestStore?
    private var seats: LiveSeatStore?
    private var guestSubscriptions = Set<AnyCancellable>()
    private var resolvedApplicants = Set<String>()
    private var actionInProgress = false

    private let requestsButton = UIButton(type: .system)
    private let membersButton = UIButton(type: .system)
    var layoutButton: UIButton { startLiveButton }

    // MARK: - Co-guest configuration

    private func setSeatApplicationMode() {
        setButtonState(layoutButton, titleKey: "LiveAPI.GuestManagement.Configuring", enabled: false)
        seats?.setSeatMode(mode: .apply) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.guest != nil else { return }
                switch result {
                case .success: self.setDefaultLayout()
                case .failure(let error): self.handleStartFailure(self.formatSDKError(error))
                }
            }
        }
    }

    private func setDefaultLayout() {
        guest?.setLayoutTemplate(template: .dynamicLayout) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.guest != nil else { return }
                switch result {
                case .success:
                    self.observeCoGuestState()
                    self.showSecondaryActions(true)
                    self.refreshGuestControls()
                case .failure(let error): self.handleStartFailure(self.formatSDKError(error))
                }
            }
        }
    }

    // MARK: - Requests and connected guests

    private var connectedGuests: [SeatUserInfo] {
        guard let guest, let host = LoginStore.shared.state.value.loginUserInfo?.userID else { return [] }
        var seen: Set = [host]
        return guest.state.value.connected.filter {
            ($0.liveID.isEmpty || $0.liveID == liveID) && $0.role != .owner
                && !$0.userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert($0.userID).inserted
        }
    }

    private var applicants: [LiveUserInfo] {
        guard let guest, let host = LoginStore.shared.state.value.loginUserInfo?.userID else { return [] }
        var seen = Set(connectedGuests.map(\.userID))
        seen.insert(host)
        seen.formUnion(resolvedApplicants)
        return guest.state.value.applicants.filter {
            !$0.userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert($0.userID).inserted
        }
    }

    private func replyToApplication(userID: String, accept: Bool) {
        guard let guest, !actionInProgress, applicants.contains(where: { $0.userID == userID }) else { return }
        if accept && isFull { return showMessage(localize("LiveAPI.GuestManagement.Full")) }
        setActionInProgress(true)
        let completion: CompletionClosure = { [weak self] result in
            self?.handleSeatActionResult(result, replyingTo: userID)
        }
        if accept {
            guest.acceptApplication(userID: userID, completion: completion)
        } else {
            guest.rejectApplication(userID: userID, completion: completion)
        }
    }

    private func setGuestMuted(_ muted: Bool, userID: String) {
        guard let seats, !actionInProgress,
            connectedGuests.first(where: { $0.userID == userID })?.allowOpenMicrophone == muted
        else { return }
        setActionInProgress(true)
        let completion: CompletionClosure = { [weak self] result in self?.handleSeatActionResult(result) }
        if muted {
            seats.closeRemoteMicrophone(userID: userID, completion: completion)
        } else {
            seats.openRemoteMicrophone(userID: userID, policy: .unlockOnly, completion: completion)
        }
    }

    // Keep the confirmed IDs. Guests who joined while the alert was open stay on their seats.
    private func removeGuests(_ userIDs: ArraySlice<String>) {
        let members = Set(connectedGuests.map(\.userID))
        let remaining = userIDs.drop(while: { !members.contains($0) })
        guard let userID = remaining.first else { return setActionInProgress(false) }
        seats?.kickUserOutOfSeat(userID: userID) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.seats != nil else { return }
                switch result {
                case .success: self.removeGuests(remaining.dropFirst())
                case .failure(let error):
                    self.showMessage(self.formatSDKError(error))
                    self.setActionInProgress(false)
                }
            }
        }
    }

    // MARK: - Seat layouts

    // Guest capacities exclude the host's seat.
    private typealias LayoutOption = (
        seatTemplate: SeatLayoutTemplate, template: CoGuestLayoutTemplate, capacity: Int, titleKey: String
    )
    private static let layouts: [LayoutOption] = [
        (.videoDynamicGrid9Seats, .dynamicLayout, 8, "LiveAPI.GuestManagement.Dynamic"),
        (.videoDynamicFloat7Seats, .floatLayout, 6, "LiveAPI.GuestManagement.Float"),
        (.videoFixedFloat7Seats, .columnLayout, 6, "LiveAPI.GuestManagement.Column"),
        (.videoFixedGrid9Seats, .gridLayout, 8, "LiveAPI.GuestManagement.Grid"),
    ]

    private var currentLayout: LayoutOption? {
        let room = LiveListStore.shared.state.value.currentLive
        guard room.liveID == liveID else { return nil }
        return Self.layouts.first { $0.seatTemplate == room.seatTemplate }
    }

    private var isFull: Bool {
        guard let currentLayout else { return false }
        return connectedGuests.count >= currentLayout.capacity
    }

    func changeSeatLayout(_ template: CoGuestLayoutTemplate) {
        guard let guest, !guestSubscriptions.isEmpty, !actionInProgress, template != currentLayout?.template,
            let option = Self.layouts.first(where: { $0.template == template })
        else { return }
        guard connectedGuests.count <= option.capacity else {
            return showMessage(localize("LiveAPI.GuestManagement.Capacity", option.capacity))
        }
        setActionInProgress(true)
        guest.setLayoutTemplate(template: template) { [weak self] result in
            self?.handleSeatActionResult(result)
        }
    }

    override func stopLive(pushEnded: Bool = false) {
        guestSubscriptions.removeAll()
        guest = nil
        seats = nil
        resolvedApplicants.removeAll()
        actionInProgress = false
        super.stopLive(pushEnded: pushEnded)
    }

    // MARK: - SDK callbacks

    private func observeCoGuestState() {
        guard let guest else { return }
        guest.state.subscribe().combineLatest(LiveListStore.shared.state.subscribe())
            .receive(on: DispatchQueue.main).sink { [weak self] state, _ in
                self?.resolvedApplicants.formIntersection(state.applicants.map(\.userID))
                self?.refreshGuestControls()
            }.store(in: &guestSubscriptions)
        // A cancellation or another host's reply can arrive before the applicant list changes.
        guest.hostEventPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
            switch event {
            case .onGuestApplicationReceived(let user):
                self?.resolvedApplicants.remove(user.userID)
            case .onGuestApplicationCancelled(let user), .onGuestApplicationProcessedByOtherHost(let user, _):
                self?.resolvedApplicants.insert(user.userID)
            default: return
            }
            self?.refreshGuestControls()
        }.store(in: &guestSubscriptions)
    }

    private func handleSeatActionResult(_ result: Result<Void, ErrorInfo>, replyingTo userID: String? = nil) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.guest != nil else { return }
            switch result {
            case .success:
                if let userID { self.resolvedApplicants.insert(userID) }
            case .failure(let error): self.showMessage(self.formatSDKError(error))
            }
            self.setActionInProgress(false)
        }
    }

    private func formatSDKError(_ error: ErrorInfo) -> String {
        localize("LiveAPI.CoGuest.Failed", error.code, error.message)
    }

    // MARK: - Live callbacks

    override func didPreparePreview() {
        layoutButton.isHidden = false
        startLive()
    }

    override func didStartLive() {
        guest = CoGuestStore.create(liveID: liveID)
        seats = LiveSeatStore.create(liveID: liveID)
        setSeatApplicationMode()
    }

    override func handleStartFailure(_ message: String) {
        showMessage(message)
        bindButton(layoutButton, identifier: "guestManagement.retry", onTap: #selector(retryStartOrConfiguration))
        setButtonState(layoutButton, titleKey: "LiveAPI.Common.Retry")
    }

    // MARK: - Host controls

    override func setupControls() {
        title = localize("LiveAPI.Home.HostCoGuestManagement.Title")
        setupVideoLayout(button: layoutButton, secondaryButtons: [requestsButton, membersButton])
        setReadOnlyLiveID(liveID, identifier: "guestManagement.liveID")
        bindButton(requestsButton, identifier: "guestManagement.requests", onTap: #selector(showGuestRequests))
        bindButton(membersButton, identifier: "guestManagement.members", onTap: #selector(showConnectedGuests))
        layoutButton.isHidden = true
    }

    @objc private func retryStartOrConfiguration() {
        guard layoutButton.isEnabled else { return }
        layoutButton.removeTarget(self, action: #selector(retryStartOrConfiguration), for: .touchUpInside)
        showMessage(nil)
        if guest == nil {
            layoutButton.isHidden = true
            startPreview()
        } else {
            setSeatApplicationMode()
        }
    }

    private func setActionInProgress(_ busy: Bool) {
        actionInProgress = busy
        if busy { showMessage(nil) }
        refreshGuestControls()
    }

    private func refreshGuestControls() {
        let enabled = !actionInProgress
        setButtonState(
            requestsButton, titleKey: "LiveAPI.GuestManagement.Requests", count: applicants.count, enabled: enabled)
        setButtonState(
            membersButton, titleKey: "LiveAPI.GuestManagement.Members", count: connectedGuests.count, enabled: enabled)
        memberSheet?.reloadMembers(actionsEnabled: enabled)

        let selected = currentLayout?.template
        let actions = Self.layouts.map { option in
            let checked = option.template == selected
            return UIAction(title: localize(option.titleKey), state: checked ? .on : .off) { [weak self] _ in
                self?.changeSeatLayout(option.template)
            }
        }
        layoutButton.accessibilityIdentifier = "guestManagement.layout"
        layoutButton.isEnabled = enabled
        setSelectionMenu(
            layoutButton, titleKey: "LiveAPI.GuestManagement.Layout",
            placeholderKey: "LiveAPI.GuestManagement.ChooseLayout", actions: actions)
    }

    @objc private func showGuestRequests() {
        let sheet = LiveMemberListViewController.guestRequests(
            rows: { [weak self] in
                guard let self else { return [] }
                let canAccept = !self.isFull
                return self.applicants.map { ($0.userID, $0.userName, canAccept) }
            },
            onReply: { [weak self] id, accept in self?.replyToApplication(userID: id, accept: accept) })
        sheet.present(from: self)
    }

    @objc private func showConnectedGuests() {
        let sheet = LiveMemberListViewController.connectedGuests(
            rows: { [weak self] in
                self?.connectedGuests.map { ($0.userID, $0.userName, $0.allowOpenMicrophone) } ?? []
            },
            onMute: { [weak self] id, mute in self?.setGuestMuted(mute, userID: id) },
            onRemove: { [weak self] id in self?.confirmRemoval(of: id) })
        sheet.present(from: self)
    }

    private func confirmRemoval(of userID: String?) {
        let userIDs = userID.map { [$0] } ?? connectedGuests.map(\.userID)
        guard !userIDs.isEmpty, !actionInProgress, let sheet = memberSheet else { return }
        sheet.confirmGuestRemoval(userID: userID, count: userIDs.count) { [weak self] in
            guard let self, self.seats != nil, !self.actionInProgress else { return }
            self.setActionInProgress(true)
            self.removeGuests(userIDs[...])
        }
    }
}
