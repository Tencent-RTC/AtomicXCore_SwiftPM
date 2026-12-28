import SnapKit
import UIKit

class LiveListLayoutViewController: UIViewController {
    struct Row {
        let id, title, owner: String
    }

    func row(at index: Int) -> Row { fatalError("Override row(at:)") }
    func refresh() {}
    func loadMore() {}

    private var count = 0
    private var hasMore = false
    private var loading = false
    private var failure: (refresh: Bool, message: String)?
    private let refreshControl = UIRefreshControl()
    private let emptyStatus = LiveListStatusView()
    private let layout = UICollectionViewFlowLayout()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localize("LiveAPI.LiveList.Title")
        view.backgroundColor = .systemGroupedBackground
        view.tintColor = UIColor(red: 66 / 255, green: 111 / 255, blue: 200 / 255, alpha: 1)
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: localize("LiveAPI.Common.Refresh"), style: .plain, target: self, action: #selector(requestRefresh)
        )
        navigationItem.rightBarButtonItem?.accessibilityIdentifier = "liveList.refresh"

        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 16
        layout.sectionInset = UIEdgeInsets(top: 16, left: 16, bottom: 0, right: 16)
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.allowsSelection = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "liveList.collection"
        collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "text")
        collectionView.register(LiveListFooter.self,
                                forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter,
                                withReuseIdentifier: LiveListFooter.reuseIdentifier)
        collectionView.refreshControl = refreshControl
        refreshControl.addTarget(self, action: #selector(requestRefresh), for: .valueChanged)
        emptyStatus.onRetry = { [weak self] in self?.retry() }
        emptyStatus.accessibilityIdentifier = "liveList.status"
        collectionView.backgroundView = emptyStatus

        view.addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalToSuperview()
        }
        renderStatus()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        refreshControl.endRefreshing()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let titleHeight = UIFont.preferredFont(forTextStyle: .subheadline).lineHeight
        let ownerHeight = UIFont.preferredFont(forTextStyle: .caption1).lineHeight * 2
        let size = CGSize(width: max(1, collectionView.bounds.width - 32), height: ceil(titleHeight + ownerHeight + 24))
        if layout.itemSize != size {
            layout.itemSize = size
            layout.invalidateLayout()
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory {
            view.setNeedsLayout()
        }
    }

    @objc private func requestRefresh() {
        guard !loading else { refreshControl.endRefreshing(); return }
        refresh()
    }

    private func retry() {
        if failure?.refresh == false { loadMore() } else { refresh() }
    }

    func showLoading() {
        failure = nil
        loading = true
        renderStatus()
    }

    func displayRows(count: Int, hasMore: Bool) {
        self.count = count
        self.hasMore = hasMore
        loading = false
        refreshControl.endRefreshing()
        collectionView.reloadData()
        renderStatus()
    }

    func showFailure(_ message: String, refresh: Bool) {
        failure = (refresh, message)
        loading = false
        refreshControl.endRefreshing()
        renderStatus()
    }

    private func renderStatus() {
        let busy = loading
        navigationItem.rightBarButtonItem?.isEnabled = !busy
        emptyStatus.isHidden = count > 0
        emptyStatus.configure(
            message: failure?.message ?? localize(busy ? "LiveAPI.LiveList.Loading" : "LiveAPI.LiveList.Empty"),
            loading: busy,
            retry: failure != nil
        )
        for footer in collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter) {
            if let footer = footer as? LiveListFooter { configure(footer) }
        }
        layout.invalidateLayout()
    }

    private func configure(_ footer: LiveListFooter) {
        footer.status.onRetry = { [weak self] in self?.retry() }
        let busy = loading
        let message = failure?.message ?? (busy ? localize("LiveAPI.LiveList.Loading") : (hasMore ? "" : localize("LiveAPI.LiveList.EndOfList")))
        footer.status.configure(message: message, loading: busy, retry: failure != nil)
    }
}

extension LiveListLayoutViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "text", for: indexPath)
        let room = row(at: indexPath.item)
        var content = UIListContentConfiguration.subtitleCell()
        content.text = room.title.isEmpty ? room.id : room.title
        content.secondaryText = room.owner.isEmpty ? room.id : localize("LiveAPI.LiveList.OwnerAndID", room.owner, room.id)
        cell.contentConfiguration = content
        cell.backgroundConfiguration = .listGroupedCell()
        cell.accessibilityIdentifier = "liveList.room.\(room.id)"
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard indexPath.item < count else { return }
        if indexPath.item >= count - 4, hasMore, !loading, failure == nil { loadMore() }
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let view = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                                                                  withReuseIdentifier: LiveListFooter.reuseIdentifier,
                                                                  for: indexPath)
        if let footer = view as? LiveListFooter { configure(footer) }
        return view
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        referenceSizeForFooterInSection section: Int) -> CGSize {
        guard count > 0 else { return .zero }
        let labelHeight = UIFont.preferredFont(forTextStyle: .footnote).lineHeight
        return CGSize(width: collectionView.bounds.width, height: failure == nil ? 64 : max(120, labelHeight * 4 + 60))
    }
}

private final class LiveListFooter: UICollectionReusableView {
    static let reuseIdentifier = "LiveListFooter"
    let status = LiveListStatusView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(status)
        status.snp.makeConstraints { $0.edges.equalToSuperview() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }
}

private final class LiveListStatusView: UIView {
    var onRetry: (() -> Void)?
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let label = UILabel()
    private let retryButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        label.numberOfLines = 4
        label.textAlignment = .center
        retryButton.setTitle(localize("LiveAPI.Common.Retry"), for: .normal)
        retryButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
        retryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        retryButton.accessibilityIdentifier = "liveList.retry"
        retryButton.addTarget(self, action: #selector(retry), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [spinner, label, retryButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(24)
        }
        label.snp.makeConstraints { $0.width.lessThanOrEqualTo(stack.snp.width) }
        retryButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(.high) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    func configure(message: String, loading: Bool, retry: Bool) {
        label.text = message
        label.isHidden = message.isEmpty
        spinner.isHidden = !loading
        loading ? spinner.startAnimating() : spinner.stopAnimating()
        retryButton.isHidden = !retry
    }

    @objc private func retry() { onRetry?() }
}

/// Reusable member sheet. The presenting example supplies the latest rows and actions.
final class LiveMemberListViewController: UIViewController, UITableViewDataSource {
    struct Action {
        let id: String
        let titleKey: String
        var destructive = false
        var enabled = true
        let perform: () -> Void
    }

    struct Row {
        let userID: String
        let name: String
        let actions: [Action]
    }

    private let table = UITableView()
    private let emptyLabel = UILabel()
    private let message = UILabel()
    private let footer = UIButton(type: .system)
    private let showsFooterWhenEmpty: Bool
    private let loadRows: () -> [Row]
    private var rows: [Row] = []
    private var actionsEnabled = true

    init(
        title: String, empty: String, footerAction: Action? = nil, showsFooterWhenEmpty: Bool = false,
        rows: @escaping () -> [Row]
    ) {
        loadRows = rows
        self.showsFooterWhenEmpty = showsFooterWhenEmpty
        super.init(nibName: nil, bundle: nil)
        self.title = title
        emptyLabel.text = empty
        if let footerAction { configureButton(footer, action: footerAction) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func present(from presenter: UIViewController) {
        let largeText = presenter.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        modalPresentationStyle = .pageSheet
        sheetPresentationController?.detents = largeText ? [.large()] : [.medium(), .large()]
        sheetPresentationController?.prefersGrabberVisible = true
        presenter.present(self, animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let heading = UILabel()
        heading.text = title
        heading.accessibilityTraits = .header
        heading.font = .preferredFont(forTextStyle: .headline)
        let close = UIButton(type: .close)
        close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        close.snp.makeConstraints { $0.size.equalTo(44) }
        let header = UIStackView(arrangedSubviews: [heading, close])
        header.alignment = .center
        header.spacing = 8

        table.dataSource = self
        table.allowsSelection = false
        table.backgroundView = emptyLabel
        emptyLabel.font = .preferredFont(forTextStyle: .body)
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        message.textColor = .systemRed
        message.font = .preferredFont(forTextStyle: .footnote)
        for label in [heading, emptyLabel, message] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
        let stack = UIStackView(arrangedSubviews: [header, table, footer])
        stack.axis = .vertical
        stack.spacing = 8
        view.addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide).inset(16) }
        reloadMembers()
    }

    func reloadMembers(actionsEnabled: Bool = true) {
        self.actionsEnabled = actionsEnabled
        rows = loadRows()
        emptyLabel.isHidden = !rows.isEmpty || message.text != nil
        footer.isHidden = footer.configuration == nil || (rows.isEmpty && !showsFooterWhenEmpty)
        footer.isEnabled = actionsEnabled
        table.reloadData()
    }

    func confirmGuestRemoval(userID: String?, count: Int, onConfirm: @escaping () -> Void) {
        let title = localize(userID == nil ? "LiveAPI.GuestManagement.DisconnectAll" : "LiveAPI.GuestManagement.Remove")
        let message =
            userID.map { localize("LiveAPI.GuestManagement.ConfirmRemove", $0) }
            ?? localize("LiveAPI.GuestManagement.ConfirmAll", count)
        confirmRemoval(title: title, message: message, onConfirm: onConfirm)
    }

    func confirmAudienceRemoval(userID: String, onConfirm: @escaping () -> Void) {
        confirmRemoval(
            title: localize("LiveAPI.AudienceManagement.Remove"),
            message: localize("LiveAPI.AudienceManagement.ConfirmRemove", userID), onConfirm: onConfirm)
    }

    private func confirmRemoval(title: String, message: String, onConfirm: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localize("LiveAPI.Common.Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: title, style: .destructive) { _ in onConfirm() })
        present(alert, animated: true)
    }

    func showMessage(_ text: String?) {
        message.text = text
        emptyLabel.isHidden = !rows.isEmpty || text != nil
        guard let text else {
            table.tableHeaderView = nil
            return
        }
        resizeMessageHeader()
        table.layoutIfNeeded()
        table.setContentOffset(CGPoint(x: 0, y: -table.adjustedContentInset.top), animated: false)
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if message.text != nil { resizeMessageHeader() }
    }

    // Let long SDK errors scroll with the members, leaving the footer reachable.
    private func resizeMessageHeader() {
        let width = table.bounds.width
        guard width > 0 else { return }
        let height = message.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let size = CGSize(width: width, height: ceil(height) + 8)
        guard table.tableHeaderView == nil || message.bounds.size != size else { return }
        message.frame = CGRect(origin: .zero, size: size)
        table.tableHeaderView = message
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = rows[indexPath.row]
        let cell = UITableViewCell()
        let name = UILabel()
        name.font = .preferredFont(forTextStyle: .body)
        name.adjustsFontForContentSizeCategory = true
        name.numberOfLines = 0
        name.text = row.name.isEmpty ? row.userID : row.name
        let userID = UILabel()
        userID.text = row.userID
        userID.isHidden = name.text == row.userID
        userID.font = .preferredFont(forTextStyle: .footnote)
        userID.textColor = .secondaryLabel
        userID.adjustsFontForContentSizeCategory = true
        userID.numberOfLines = 0

        let buttons = UIStackView()
        buttons.spacing = 8
        buttons.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        buttons.distribution = .fillEqually
        for action in row.actions {
            let button = UIButton(type: .system)
            configureButton(button, action: action)
            button.isEnabled = action.enabled && actionsEnabled
            button.accessibilityIdentifier = action.id + "." + row.userID
            button.accessibilityLabel = localize("LiveAPI.Common.MemberAction", localize(action.titleKey), row.userID)
            buttons.addArrangedSubview(button)
        }
        let content = UIStackView(arrangedSubviews: [name, userID, buttons])
        content.axis = .vertical
        content.spacing = 8
        content.setCustomSpacing(2, after: name)
        cell.contentView.addSubview(content)
        content.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.top.bottom.equalToSuperview().inset(12)
        }
        return cell
    }

    private func configureButton(_ button: UIButton, action: Action) {
        button.configuration = .tinted()
        if action.destructive { button.tintColor = .systemRed }
        button.setTitle(localize(action.titleKey), for: .normal)
        button.titleLabel?.numberOfLines = 0
        button.accessibilityIdentifier = action.id
        button.isEnabled = action.enabled
        button.addAction(UIAction { _ in action.perform() }, for: .touchUpInside)
        button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
    }
}

// MARK: - Guest and audience lists

extension LiveMemberListViewController {
    static func audience(
        rows: @escaping () -> [(userID: String, name: String, isMuted: Bool)],
        onRefresh: @escaping () -> Void,
        onMute: @escaping (_ userID: String, _ muted: Bool) -> Void,
        onRemove: @escaping (String) -> Void
    ) -> LiveMemberListViewController {
        let refresh = Action(id: "audience.refresh", titleKey: "LiveAPI.Common.Refresh", perform: onRefresh)
        return LiveMemberListViewController(
            title: localize("LiveAPI.AudienceManagement.List"),
            empty: localize("LiveAPI.AudienceManagement.Empty"),
            footerAction: refresh, showsFooterWhenEmpty: true
        ) {
            rows().map { user in
                let mute = Action(
                    id: "audience.mute",
                    titleKey: user.isMuted ? "LiveAPI.AudienceManagement.Unmute" : "LiveAPI.AudienceManagement.Mute"
                ) { onMute(user.userID, !user.isMuted) }
                let remove = Action(
                    id: "audience.remove", titleKey: "LiveAPI.AudienceManagement.Remove", destructive: true
                ) { onRemove(user.userID) }
                return Row(userID: user.userID, name: user.name, actions: [mute, remove])
            }
        }
    }

    static func guestRequests(
        rows: @escaping () -> [(userID: String, name: String, canAccept: Bool)],
        onReply: @escaping (_ userID: String, _ accept: Bool) -> Void
    ) -> LiveMemberListViewController {
        LiveMemberListViewController(
            title: localize("LiveAPI.GuestManagement.RequestList"),
            empty: localize("LiveAPI.GuestManagement.NoRequests")
        ) {
            rows().map { user in
                let accept = Action(
                    id: "guestManagement.accept", titleKey: "LiveAPI.GuestManagement.Accept", enabled: user.canAccept
                ) { onReply(user.userID, true) }
                let reject = Action(id: "guestManagement.reject", titleKey: "LiveAPI.GuestManagement.Reject") {
                    onReply(user.userID, false)
                }
                return Row(userID: user.userID, name: user.name, actions: [accept, reject])
            }
        }
    }

    static func connectedGuests(
        rows: @escaping () -> [(userID: String, name: String, canMute: Bool)],
        onMute: @escaping (_ userID: String, _ muted: Bool) -> Void,
        onRemove: @escaping (_ userID: String?) -> Void
    ) -> LiveMemberListViewController {
        let disconnectAll = Action(
            id: "guestManagement.disconnectAll", titleKey: "LiveAPI.GuestManagement.DisconnectAll", destructive: true
        ) { onRemove(nil) }
        return LiveMemberListViewController(
            title: localize("LiveAPI.GuestManagement.MemberList"),
            empty: localize("LiveAPI.GuestManagement.NoMembers"),
            footerAction: disconnectAll
        ) {
            rows().map { user in
                let microphone = Action(
                    id: "guestManagement.mute",
                    titleKey: user.canMute ? "LiveAPI.GuestManagement.Mute" : "LiveAPI.GuestManagement.Unlock"
                ) { onMute(user.userID, user.canMute) }
                let remove = Action(
                    id: "guestManagement.remove", titleKey: "LiveAPI.GuestManagement.Remove", destructive: true
                ) { onRemove(user.userID) }
                return Row(userID: user.userID, name: user.name, actions: [microphone, remove])
            }
        }
    }
}
