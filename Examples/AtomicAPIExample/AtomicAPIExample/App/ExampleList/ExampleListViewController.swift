import SnapKit
import UIKit

final class ExampleListViewController: UIViewController {
    typealias DestinationFactory = () -> UIViewController

    private let userID: String
    private let onLogout: () -> Void
    private let destinations: [ExampleCatalog.ID: DestinationFactory]
    private var actionsEnabled = true
    private var exampleRows: [ExampleCatalog.ID: ExampleRow] = [:]

    init(
        userID: String,
        onLogout: @escaping () -> Void,
        destinations: [ExampleCatalog.ID: DestinationFactory]
    ) {
        self.userID = userID
        self.onLogout = onLogout
        self.destinations = destinations
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureNavigation()
        buildContent()
        updateAvailability()
    }

    func setActionsEnabled(_ enabled: Bool) {
        actionsEnabled = enabled
        guard isViewLoaded else { return }
        updateAvailability()
    }

    private func updateAvailability() {
        navigationItem.rightBarButtonItem?.isEnabled = actionsEnabled
        for (id, row) in exampleRows {
            row.setAvailable(actionsEnabled && destinations[id] != nil)
        }
    }

    @objc private func logoutTapped() {
        guard actionsEnabled else { return }
        onLogout()
    }

    private func configureNavigation() {
        title = localize("LiveAPI.Home.Title")
        overrideUserInterfaceStyle = .light
        view.backgroundColor = ExampleListStyle.background
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.hidesBackButton = true
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: localize("LiveAPI.Login.LogOut"), style: .plain, target: self, action: #selector(logoutTapped)
        )
        navigationItem.rightBarButtonItem?.accessibilityIdentifier = "exampleList.logout"

        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .white
        appearance.shadowColor = ExampleListStyle.separator
        appearance.titleTextAttributes = [
            .foregroundColor: ExampleListStyle.navigationTitle,
            .font: UIFont.systemFont(ofSize: 18, weight: .semibold)
        ]
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactAppearance = appearance
    }

    private func buildContent() {
        let scrollView = UIScrollView()
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.accessibilityIdentifier = "exampleList.scrollView"
        view.addSubview(scrollView)

        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 24
        scrollView.addSubview(content)

        for section in ExampleCatalog.sections {
            content.addArrangedSubview(makeSection(section))
        }
        content.addArrangedSubview(makeAccountFooter())

        scrollView.snp.makeConstraints { make in
            make.top.bottom.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
        }
        content.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(UIEdgeInsets(top: 16, left: 16, bottom: 20, right: 16))
            make.width.equalTo(scrollView.frameLayoutGuide).offset(-32)
        }
    }

    private func makeSection(_ section: ExampleCatalog.Section) -> UIView {
        let heading = UILabel()
        heading.text = section.title
        heading.font = ExampleListStyle.font(size: 14, weight: .medium, textStyle: .footnote)
        heading.textColor = ExampleListStyle.secondary
        heading.numberOfLines = 0
        heading.adjustsFontForContentSizeCategory = true
        heading.accessibilityTraits = .header

        let headingContainer = UIView()
        headingContainer.addSubview(heading)
        heading.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(14)
        }

        let rows = UIStackView()
        rows.axis = .vertical
        rows.backgroundColor = .white
        rows.layer.cornerRadius = 12
        rows.layer.cornerCurve = .continuous
        rows.layer.borderWidth = 1
        rows.layer.borderColor = ExampleListStyle.border.cgColor
        rows.clipsToBounds = true

        for (index, item) in section.items.enumerated() {
            let row = ExampleRow(item: item)
            exampleRows[item.id] = row
            row.addAction(UIAction { [weak self] _ in
                guard let self, self.actionsEnabled, let makeDestination = self.destinations[item.id] else { return }
                self.navigationController?.pushViewController(makeDestination(), animated: true)
            }, for: .touchUpInside)
            rows.addArrangedSubview(row)
            if index < section.items.count - 1 {
                rows.addArrangedSubview(makeSeparator())
            }
        }

        let sectionView = UIStackView(arrangedSubviews: [headingContainer, rows])
        sectionView.axis = .vertical
        sectionView.spacing = 10
        return sectionView
    }

    private func makeSeparator() -> UIView {
        let container = UIView()
        let line = UIView()
        line.backgroundColor = ExampleListStyle.separator
        container.addSubview(line)
        container.snp.makeConstraints { make in
            make.height.equalTo(1)
        }
        line.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalToSuperview().inset(58)
            make.trailing.equalToSuperview().inset(14)
        }
        return container
    }

    private func makeAccountFooter() -> UIView {
        let account = UILabel()
        account.text = localize("LiveAPI.Home.CurrentAccount", userID)
        account.font = ExampleListStyle.font(size: 13, weight: .regular, textStyle: .footnote)
        account.textColor = ExampleListStyle.secondary
        account.numberOfLines = 0
        account.textAlignment = .center
        account.adjustsFontForContentSizeCategory = true
        account.accessibilityIdentifier = "exampleList.currentAccount"

        return account
    }
}

private final class ExampleRow: UIControl {
    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? ExampleListStyle.highlight : .clear }
    }

    init(item: ExampleCatalog.Item) {
        super.init(frame: .zero)
        setAvailable(false)
        isAccessibilityElement = true
        accessibilityLabel = localize("LiveAPI.Home.RowAccessibility", item.title, item.description)
        accessibilityIdentifier = "exampleList.\(item.id.rawValue)"

        let iconContainer = UIView()
        iconContainer.backgroundColor = ExampleListStyle.iconBackground
        iconContainer.layer.cornerRadius = 8
        let icon = UIImageView(image: (UIImage(named: item.iconName) ?? UIImage(systemName: item.iconName))?.withRenderingMode(.alwaysTemplate))
        icon.tintColor = ExampleListStyle.icon
        icon.contentMode = .scaleAspectFit
        iconContainer.addSubview(icon)
        iconContainer.snp.makeConstraints { make in
            make.size.equalTo(32)
        }
        icon.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(20)
        }

        let title = UILabel()
        title.text = item.title
        title.font = ExampleListStyle.font(size: 16, weight: .medium, textStyle: .body)
        title.textColor = ExampleListStyle.title
        title.numberOfLines = 0
        title.adjustsFontForContentSizeCategory = true

        let description = UILabel()
        description.text = item.description
        description.font = ExampleListStyle.font(size: 13, weight: .regular, textStyle: .footnote)
        description.textColor = ExampleListStyle.secondary
        description.numberOfLines = 0
        description.adjustsFontForContentSizeCategory = true

        let copy = UIStackView(arrangedSubviews: [title, description])
        copy.axis = .vertical
        copy.spacing = 3

        let content = UIStackView(arrangedSubviews: [iconContainer, copy])
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = 12
        content.isUserInteractionEnabled = false
        addSubview(content)

        let chevron = UIImageView(image: UIImage(named: "example_chevron"))
        chevron.contentMode = .scaleAspectFit
        chevron.snp.makeConstraints { make in
            make.size.equalTo(CGSize(width: 10, height: 14))
        }
        content.addArrangedSubview(chevron)

        snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(72)
        }
        content.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(14)
        }
    }

    func setAvailable(_ available: Bool) {
        isEnabled = available
        accessibilityTraits = available ? .button : [.button, .notEnabled]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable")
    }
}

private enum ExampleListStyle {
    static let background = UIColor(red: 243 / 255, green: 245 / 255, blue: 248 / 255, alpha: 1)
    static let navigationTitle = UIColor(red: 32 / 255, green: 44 / 255, blue: 66 / 255, alpha: 1)
    static let title = UIColor(red: 36 / 255, green: 49 / 255, blue: 73 / 255, alpha: 1)
    static let secondary = UIColor(red: 99 / 255, green: 113 / 255, blue: 137 / 255, alpha: 1)
    static let accent = UIColor(red: 50 / 255, green: 104 / 255, blue: 219 / 255, alpha: 1)
    static let icon = UIColor(red: 66 / 255, green: 111 / 255, blue: 200 / 255, alpha: 1)
    static let iconBackground = UIColor(red: 239 / 255, green: 244 / 255, blue: 252 / 255, alpha: 1)
    static let border = UIColor(red: 231 / 255, green: 235 / 255, blue: 242 / 255, alpha: 1)
    static let separator = UIColor(red: 237 / 255, green: 240 / 255, blue: 245 / 255, alpha: 1)
    static let highlight = UIColor(red: 237 / 255, green: 243 / 255, blue: 255 / 255, alpha: 1)

    static func font(size: CGFloat, weight: UIFont.Weight, textStyle: UIFont.TextStyle) -> UIFont {
        UIFontMetrics(forTextStyle: textStyle).scaledFont(for: .systemFont(ofSize: size, weight: weight))
    }
}
