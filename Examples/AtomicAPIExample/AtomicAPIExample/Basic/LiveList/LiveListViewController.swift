import AtomicXCore
import UIKit

final class LiveListViewController: LiveListLayoutViewController {
    private let liveListStore = LiveListStore.shared
    private var liveList: [LiveInfo] = []
    private var nextCursor = ""
    private var requestID: UUID?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        requestID = nil
    }

    override func refresh() { fetchLiveList(cursor: "") }
    override func loadMore() { fetchLiveList(cursor: nextCursor) }

    private func fetchLiveList(cursor: String) {
        guard requestID == nil else { return }
        let id = UUID()
        requestID = id
        showLoading()

        liveListStore.fetchLiveList(cursor: cursor, count: 20) { [weak self, liveListStore] result in
            let snapshot = result.map { liveListStore.state.value }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requestID == id else { return }
                self.requestID = nil
                switch snapshot {
                case .success(let state):
                    self.liveList = state.liveList  // Includes previous pages.
                    self.nextCursor = state.liveListCursor
                    let hasMore = !self.nextCursor.isEmpty && self.nextCursor != cursor
                    self.displayRows(count: self.liveList.count, hasMore: hasMore)
                case .failure(let error):
                    let detail = error.message.isEmpty ? localize("LiveAPI.LiveList.TryAgainLater") : error.message
                    let message = localize("LiveAPI.LiveList.FetchFailed", error.code, detail)
                    self.showFailure(message, refresh: cursor.isEmpty)
                }
            }
        }
    }

    override func row(at index: Int) -> Row {
        let live = liveList[index]
        let owner = live.liveOwner.userName.isEmpty ? live.liveOwner.userID : live.liveOwner.userName
        return Row(id: live.liveID, title: live.liveName, owner: owner)
    }
}
