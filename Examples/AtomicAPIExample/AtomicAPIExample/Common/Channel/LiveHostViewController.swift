import SnapKit
import UIKit

/// Publish on entry and show the feature's content once the host is connected.
class LiveHostViewController: StartLiveViewController {
    var onLiveStarted: ((String) -> Void)?
    var onLiveStopping: (() -> Void)?
    private let content: UIView

    init(userID: String, content: UIView) {
        self.content = content
        super.init(userID: userID)
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:content:)") }

    override func setupControls() {
        setReadOnlyLiveID(liveID, identifier: "host.liveID")
        liveIDField.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
        configureHostButton(startLiveButton, identifier: "host.retry", onTap: #selector(retryStartLive))
        content.isHidden = true
        setupVideoLayout(controls: [liveIDField, message, startLiveButton, content], maxHeight: 0.65)
    }

    final func configureHostButton(_ button: UIButton, identifier: String, onTap: Selector) {
        button.configuration = .filled()
        button.titleLabel?.numberOfLines = 0
        button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44).priority(999) }
        bindButton(button, identifier: identifier, onTap: onTap)
    }

    override func didPreparePreview() {
        startLive()
    }

    override func didStartLive() {
        startLiveButton.isHidden = true
        content.isHidden = false
        onLiveStarted?(liveID)
    }

    override func handleStartFailure(_ message: String) {
        showMessage(message)
        setButtonState(startLiveButton, titleKey: "LiveAPI.Common.Retry")
    }

    @objc private func retryStartLive() {
        guard startLiveButton.isEnabled else { return }
        showMessage(nil)
        startPreview()
    }

    override func stopLive(pushEnded: Bool = false) {
        if !content.isHidden {
            onLiveStopping?()
            content.isHidden = true
        }
        super.stopLive(pushEnded: pushEnded)
    }
}
