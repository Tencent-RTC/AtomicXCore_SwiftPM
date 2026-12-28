import AtomicXCore
import Combine
import UIKit

/// A one-on-one battle runs inside an existing host connection.
final class BattleViewController: CoHostViewController {
    private enum Battle: Equatable {
        case idle, sending, sent(String), received(String), starting(String), active(String)
    }

    private var store: BattleStore?
    private var subscriptions = Set<AnyCancellable>()
    private var battle = Battle.idle
    private var operation: UUID?

    override func didStartLive() {
        super.didStartLive()
        let store = BattleStore.create(liveID: liveID)
        self.store = store
        store.battleEventPublisher.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.handleBattleEvent($0) }.store(in: &subscriptions)
        store.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] state in
            guard let self, let host = self.remoteHost else { return }
            if let info = state.currentBattleInfo {
                guard self.battle != .active(info.battleID),
                      state.battleUsers.contains(where: { $0.userID == host.userID }) else { return }
                self.showBattle(.active(info.battleID))
            } else if case .active = self.battle {
                self.showBattle(.idle)
            }
        }.store(in: &subscriptions)
    }

    private func requestBattle() {
        guard let host = remoteHost, battle == .idle, store?.state.value.currentBattleInfo == nil else { return }
        let config = BattleConfig(duration: 60, needResponse: true)
        let id = UUID()
        operation = id
        battle = .sending
        panel.show(localize("LiveAPI.Host.Working"))
        showMessage(nil)
        store?.requestBattle(config: config, userIDList: [host.userID], timeout: 15) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.operation == id, self.remoteHost?.userID == host.userID else { return }
                switch result {
                case .success(let (info, codes)):
                    if let code = codes[host.userID], code != 0 {
                        return self.showBattle(.idle, localize("LiveAPI.Battle.Failed", code))
                    }
                    guard codes[host.userID] == 0, !info.battleID.isEmpty else {
                        return self.showBattle(.idle, localize("LiveAPI.Battle.NoResult"))
                    }
                    self.showBattle(.sent(info.battleID))
                case .failure(let error):
                    self.showBattle(.idle, localize("LiveAPI.Host.Error", error.code, error.message))
                }
            }
        }
    }

    private func handleBattleAction(accept: Bool) {
        guard let store, let host = remoteHost, operation == nil else { return }
        switch battle {
        case .idle:
            requestBattle()
        case .sent(let id):
            store.cancelBattleRequest(battleId: id, userIdList: [host.userID], completion: battleResult(success: .idle))
        case .received(let id):
            if accept {
                store.acceptBattle(battleID: id, completion: battleResult(success: .starting(id)))
            } else {
                store.rejectBattle(battleID: id, completion: battleResult(success: .idle))
            }
        case .active(let id) where store.state.value.currentBattleInfo?.battleID == id:
            store.exitBattle(battleID: id, completion: battleResult(success: .idle))
        default: break
        }
    }

    private func handleBattleEvent(_ event: BattleEvent) {
        guard let host = remoteHost else { return }
        switch event {
        case .onBattleRequestReceived(let id, let from, let to):
            guard battle == .idle, from.userID == host.userID, !id.isEmpty,
                  from.liveID.isEmpty || from.liveID == host.liveID, to.liveID.isEmpty || to.liveID == liveID,
                  to.userID == LoginStore.shared.state.value.loginUserInfo?.userID else { return }
            showBattle(.received(id))
        case .onBattleRequestAccept(let id, _, _) where battle == .sent(id):
            showBattle(.starting(id))
        case .onBattleRequestReject(let id, _, _) where battle == .sent(id):
            showBattle(.idle, localize("LiveAPI.Host.Declined"))
        case .onBattleRequestCancelled(let id, _, _) where battle == .received(id):
            showBattle(.idle, localize("LiveAPI.Host.Cancelled"))
        case .onBattleRequestTimeout(let id, _, _):
            if battle == .sent(id) || battle == .received(id) || battle == .starting(id) {
                showBattle(.idle, localize("LiveAPI.Host.Timeout"))
            }
        case .onBattleEnded(let info, _) where battle == .active(info.battleID):
            showBattle(.idle)
        default: break
        }
    }

    private func battleResult(success: Battle) -> CompletionClosure {
        let id = UUID()
        operation = id
        panel.show(localize("LiveAPI.Host.Working"))
        showMessage(nil)
        return { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.operation == id, self.remoteHost != nil else { return }
                switch result {
                case .success:
                    if case .active = self.battle { return } // Wait for SDK end confirmation.
                    self.showBattle(success)
                case .failure(let error):
                    self.showBattle(self.battle, localize("LiveAPI.Host.Error", error.code, error.message))
                }
            }
        }
    }

    override func didDisconnectHost() {
        operation = nil
        battle = .idle
    }

    override func stopLive(pushEnded: Bool = false) {
        subscriptions.removeAll()
        if !pushEnded, let store {
            if let info = store.state.value.currentBattleInfo, operation == nil {
                store.exitBattle(battleID: info.battleID, completion: nil)
            } else if case .sent(let id) = battle, operation == nil, let host = remoteHost {
                store.cancelBattleRequest(battleId: id, userIdList: [host.userID], completion: nil)
            } else if case .received(let id) = battle, operation == nil {
                store.rejectBattle(battleID: id, completion: nil)
            }
        }
        store = nil
        didDisconnectHost()
        panel.show(nil)
        super.stopLive(pushEnded: pushEnded)
    }

    // MARK: - Battle controls

    override func setupControls() {
        super.setupControls()
        title = localize("LiveAPI.Home.Battle.Title")
    }

    private func showBattle(_ next: Battle, _ feedback: String? = nil) {
        operation = nil
        battle = next
        showMessage(feedback)
        refreshConnectedControls()
    }

    override func refreshConnectedControls() {
        guard let host = remoteHost else { return }
        switch battle {
        case .idle:
            panel.show(localize("LiveAPI.CoHost.Connected", host.liveID),
                       action: battleAction("Start"), alternative: disconnectAction)
        case .sending, .starting:
            panel.show(localize("LiveAPI.Host.Working"))
        case .sent:
            panel.show(localize("LiveAPI.Host.Waiting", host.liveID), action: battleAction("Cancel"))
        case .received:
            panel.show(localize("LiveAPI.Battle.Invited", host.liveID),
                       action: battleAction("Accept"), alternative: battleAction("Reject", accept: false))
        case .active(let id):
            guard let info = store?.state.value.currentBattleInfo, info.battleID == id else { return }
            let end = info.endTime > 0 ? Double(info.endTime) : Double(info.startTime) + info.config.duration
            panel.showCountdown(until: Date(timeIntervalSince1970: end), action: battleAction("End"))
        }
    }

    private func battleAction(_ name: String, accept: Bool = true) -> UIAction {
        UIAction(title: localize("LiveAPI.Battle." + name), identifier: .init("battle." + name)) { [weak self, battle] _ in
            guard self?.battle == battle else { return }
            self?.handleBattleAction(accept: accept)
        }
    }
}
