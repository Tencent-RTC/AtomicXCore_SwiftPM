import AtomicXCore
import Combine
import UIKit

/// Play a live stream without joining its interaction channel.
class WatchLiveViewController: LiveVideoViewController {
    private(set) var player: AtomicPlayer?
    let playButton = UIButton(type: .system)
    private let idleTimer = IdleTimer()
    private var subscriptions = Set<AnyCancellable>()

    override func setupControls() {
        setupVideoLayout(identifier: "watchLive", button: playButton, onTap: #selector(handlePlayButtonTap))
        playButton.accessibilityIdentifier = "watchLive.play"
        title = localize("LiveAPI.WatchLive.Title")
        setButtonState(playButton, titleKey: "LiveAPI.Play.Start")
    }

    // MARK: - Playback

    private func startPlay(liveID: String, in liveView: AtomicLiveView) {
        let player = AtomicPlayer()
        self.player = player
        player.setView(liveView)
        observePlayer(player, liveID: liveID)
        player.startPlay(url: "livekit://liveid=\(liveID)")
    }

    func stopPlay(_ reason: String? = nil) {
        guard let player else { return }
        subscriptions.removeAll()
        player.stopPlay()
        self.player = nil
        idleTimer.restore()
        resetPlaybackUI(reason)
    }

    private func observePlayer(_ player: AtomicPlayer, liveID: String) {
        player.state.subscribe().map(\.playbackStatus).removeDuplicates()
            .receive(on: DispatchQueue.main).sink { [weak self, weak player] status in
                guard let self, let player, self.player === player else { return }
                if status == .PLAYING { self.idleTimer.disable() }
                self.playbackChanged(status, liveID: liveID)
            }.store(in: &subscriptions)

        player.playerEvent.receive(on: DispatchQueue.main).sink { [weak self, weak player] event in
            guard let self, let player, self.player === player else { return }
            switch event {
            case .playerError(let code, let detail):
                self.stopPlay(localize("LiveAPI.WatchLive.PlaybackFailed", code.rawValue, detail))
            case .liveEnded(let reason):
                let key = reason == .ENDED_BY_HOST ? "LiveAPI.WatchLive.EndedByHost" : "LiveAPI.WatchLive.EndedByServer"
                self.stopPlay(localize(key))
            case .kickedOut(_, let detail):
                self.stopPlay(detail.isEmpty ? localize("LiveAPI.WatchLive.LeftRoom") : detail)
            default: break
            }
        }.store(in: &subscriptions)

        AppLifecycleObserver.observe { [weak player] isInBackground in
            player?.setVolume(isInBackground ? 0 : 100)
        }.store(in: &subscriptions)
    }

    // MARK: - UI and navigation

    @objc private func handlePlayButtonTap() {
        if player != nil { return stopPlay() }
        guard let liveID = validatedLiveID() else { return }
        liveIDField.isEnabled = false
        setButtonState(playButton, titleKey: "LiveAPI.Play.Stop")
        let liveView = AtomicLiveView(viewType: .playView)
        addVideoView(liveView)
        startPlay(liveID: liveID, in: liveView)
    }

    private func resetPlaybackUI(_ reason: String?) {
        removeVideoView()
        liveIDField.isEnabled = true
        setButtonState(playButton, titleKey: "LiveAPI.Play.Start")
        showMessage(reason)
    }

    func playbackChanged(_ status: PlayerPlaybackStatus, liveID: String) {
        showMessage(status == .LOADING ? localize("LiveAPI.WatchLive.LoadingVideo") : nil)
    }

    override func willMove(toParent parent: UIViewController?) {
        if parent == nil { stopPlay() }
        super.willMove(toParent: parent)
    }
}
