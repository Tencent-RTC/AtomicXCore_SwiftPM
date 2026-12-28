import AtomicXCore
import Combine
import UIKit

/// Connect two live rooms. An accepted invitation still needs a remote seat.
class CoHostViewController: LiveHostViewController {
    private enum Connection: Equatable {
        case idle, inviting(String), incoming(String), joining(String), connected(String)
    }

    let panel = HostInteractionView()
    private var coHost: CoHostStore?
    private var subscriptions = Set<AnyCancellable>()
    private var connection = Connection.idle
    private var operation: UUID?

    var remoteHost: SeatUserInfo? {
        coHost?.state.value.connected.first { host in
            guard !host.liveID.isEmpty, host.liveID != liveID, !host.userID.isEmpty else { return false }
            switch connection {
            case .idle: return true
            case .inviting(let room), .incoming(let room), .joining(let room), .connected(let room):
                return host.liveID == room
            }
        }
    }

    init(userID: String) {
        super.init(userID: userID, content: panel)
        title = localize("LiveAPI.Home.CoHost.Title")
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:)") }

    override func didStartLive() {
        super.didStartLive()
        let store = CoHostStore.create(liveID: liveID)
        coHost = store
        store.coHostEventPublisher.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.handleCoHostEvent($0) }.store(in: &subscriptions)
        store.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }
            if let host = self.remoteHost {
                if self.connection != .connected(host.liveID) { self.showConnection(.connected(host.liveID)) }
            } else if case .connected = self.connection {
                self.didDisconnectHost()
                self.showConnection(.idle)
            } else if self.operation == nil, self.connection == .idle,
                      let room = self.coHost?.state.value.applicant?.liveID, !room.isEmpty {
                self.showConnection(.incoming(room))
            }
        }.store(in: &subscriptions)
        showConnection(.idle)
    }

    private func requestHostConnection() {
        let room = (panel.targetField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !room.isEmpty, room.utf8.count <= 48 else { return showMessage(localize("LiveAPI.Common.InvalidLiveID")) }
        guard !room.contains("?") else { return showMessage(localize("LiveAPI.Common.InvalidLiveIDQuestionMark")) }
        guard room != liveID else { return showMessage(localize("LiveAPI.CoHost.Self")) }
        guard connection == .idle, remoteHost == nil, coHost?.state.value.applicant == nil else { return }
        connection = .inviting(room)
        coHost?.requestHostConnection(
            targetHost: room, layoutTemplate: .hostVideoLandscapeFixed2Seats, timeout: 15,
            completion: connectionResult(success: .inviting(room)))
    }

    private func respondToConnection(_ room: String, accept: Bool) {
        guard connection == .incoming(room), coHost?.state.value.applicant?.liveID == room, remoteHost == nil else { return }
        if accept {
            coHost?.acceptHostConnection(fromHostLiveID: room, completion: connectionResult(success: .joining(room)))
        } else {
            coHost?.rejectHostConnection(fromHostLiveID: room, completion: connectionResult(success: .idle))
        }
    }

    private func cancelHostConnection(_ room: String) {
        guard connection == .inviting(room), remoteHost == nil else { return }
        connection = .idle
        coHost?.cancelHostConnection(toHostLiveID: room, completion: connectionResult(success: .idle))
    }

    private func exitHostConnection() {
        guard remoteHost != nil else { return }
        coHost?.exitHostConnection(completion: connectionResult(success: nil))
    }

    private func connectionResult(success: Connection?) -> CompletionClosure {
        let id = UUID()
        operation = id
        panel.show(localize("LiveAPI.Host.Working"))
        showMessage(nil)
        return { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.operation == id else { return }
                switch result {
                case .success:
                    if let success { self.showConnection(success) }
                case .failure(let error):
                    self.showConnection(self.remoteHost.map { .connected($0.liveID) } ?? .idle)
                    self.showMessage(localize("LiveAPI.Host.Error", error.code, error.message))
                }
            }
        }
    }

    private func handleCoHostEvent(_ event: CoHostEvent) {
        guard remoteHost == nil else { return }
        switch event {
        case .onCoHostRequestAccepted(let host) where connection == .inviting(host.liveID):
            showConnection(.joining(host.liveID))
        case .onCoHostRequestRejected(let host) where connection == .inviting(host.liveID):
            showConnection(.idle, "LiveAPI.Host.Declined")
        case .onCoHostRequestCancelled(let host, _) where connection == .incoming(host.liveID):
            showConnection(.idle, "LiveAPI.Host.Cancelled")
        case .onCoHostRequestTimeout(let from, let to):
            if connection == .inviting(to.liveID) || connection == .incoming(from.liveID) {
                showConnection(.idle, "LiveAPI.Host.Timeout")
            }
        default: break
        }
    }

    override func stopLive(pushEnded: Bool = false) {
        subscriptions.removeAll()
        if !pushEnded, let coHost {
            if remoteHost != nil && operation == nil {
                coHost.exitHostConnection()
            } else if case .inviting(let room) = connection {
                coHost.cancelHostConnection(toHostLiveID: room, completion: nil)
            } else if let room = coHost.state.value.applicant?.liveID, !room.isEmpty {
                coHost.rejectHostConnection(fromHostLiveID: room, completion: nil)
            }
        }
        operation = nil
        coHost = nil
        connection = .idle
        super.stopLive(pushEnded: pushEnded)
    }

    // MARK: - Connection controls

    private func showConnection(_ next: Connection, _ feedback: String? = nil) {
        operation = nil
        connection = next
        showMessage(feedback.map { localize($0) })
        switch next {
        case .idle:
            panel.show(nil, action: hostAction("Invite") { $0.requestHostConnection() })
        case .inviting(let room):
            panel.show(localize("LiveAPI.Host.Waiting", room), action: hostAction("Cancel") { $0.cancelHostConnection(room) })
        case .incoming(let room):
            panel.show(localize("LiveAPI.CoHost.Invited", room),
                       action: hostAction("Accept") { $0.respondToConnection(room, accept: true) },
                       alternative: hostAction("Reject") { $0.respondToConnection(room, accept: false) })
        case .joining:
            panel.show(localize("LiveAPI.Home.Connecting"))
        case .connected:
            refreshConnectedControls()
        }
    }

    func didDisconnectHost() {}

    func refreshConnectedControls() {
        guard let host = remoteHost else { return }
        panel.show(localize("LiveAPI.CoHost.Connected", host.liveID), action: disconnectAction)
    }

    var disconnectAction: UIAction { hostAction("Disconnect") { $0.exitHostConnection() } }

    private func hostAction(_ name: String, _ perform: @escaping (CoHostViewController) -> Void) -> UIAction {
        UIAction(title: localize("LiveAPI.Host." + name), identifier: .init("coHost." + name)) { [weak self] _ in
            guard let self, self.operation == nil else { return }
            perform(self)
        }
    }
}
