import AtomicXCore
import Combine
import UIKit

/// Start the broadcast automatically. Music starts only when the host taps Play.
final class BackgroundMusicViewController: StartLiveViewController {
    private let tracks = [
        (file: "demo_bright", title: "LiveAPI.BackgroundMusic.Bright"),
        (file: "demo_afternoon", title: "LiveAPI.BackgroundMusic.Afternoon"),
        (file: "demo_quiet", title: "LiveAPI.BackgroundMusic.Quiet"),
    ]
    private let musicControls = BackgroundMusicControlsView()
    private var music: MusicStore?
    private var musicSubscriptions = Set<AnyCancellable>()
    private var activePath: String?
    private var isStartingMusic = false
    private var volumeBeforeCancel: Int?

    override func didPreparePreview() {
        startLive()
    }

    override func didStartLive() {
        let music = MusicStore.create(liveID: liveID)
        self.music = music
        music.setMusicVolume(60)
        refreshMusicControls()

        music.state.subscribe().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.refreshMusicControls()
        }.store(in: &musicSubscriptions)

        music.musicEventPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
            guard let self, !self.isStartingMusic else { return }
            switch event {
            case .playCompleted(let path) where path == self.activePath: break
            case .playError(let path, let code) where path == self.activePath:
                self.showMessage(localize("LiveAPI.BackgroundMusic.PlaybackFailed", code))
            default: return
            }
            // A delayed event must not interrupt a replay of the same file.
            guard self.playbackStatus == .idle else { return }
            self.activePath = nil
        }.store(in: &musicSubscriptions)
    }

    override func stopLive(pushEnded: Bool = false) {
        musicSubscriptions.removeAll()
        stopMusic()
        music = nil
        super.stopLive(pushEnded: pushEnded)
    }

    override func handleStartFailure(_ message: String) {
        showMessage(message)
        musicControls.showRetryButton()
    }

    // MARK: - Music playback

    private func handleMusicAction(_ action: BackgroundMusicControlsView.Action) {
        switch action {
        case .play(let index): playMusic(trackIndex: index)
        case .pause where playbackStatus == .playing: music?.pausePlay()
        case .resume where playbackStatus == .paused: music?.resumePlay()
        case .pause, .resume: break
        case .stop: stopMusic()
        case .volume(let value): music?.setMusicVolume(value)
        case .seek(let position):
            guard let duration = music?.state.value.totalDuration, duration > 0 else { return }
            guard playbackStatus == .playing || playbackStatus == .paused else { return }
            music?.seek(to: max(0, min(position, duration)))
        case .changeTrack:
            stopMusic()
            showMessage(nil)
        case .retry:
            showMessage(nil)
            startPreview()
        }
    }

    private func playMusic(trackIndex: Int) {
        guard let music, playbackStatus == .idle else { return }
        guard let path = Bundle.main.path(forResource: tracks[trackIndex].file, ofType: "wav") else {
            showMessage(localize("LiveAPI.BackgroundMusic.MissingFile"))
            return
        }

        showMessage(nil)
        activePath = path
        isStartingMusic = true
        let param = AudioMusicParam(id: trackIndex + 1, path: path, loopCount: 0)
        music.startPlay(param: param) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, let music = self.music else { return }
                self.isStartingMusic = false
                if let volume = self.volumeBeforeCancel {
                    // The old track can still start after Stop or a track change.
                    music.stopPlay()
                    music.setMusicVolume(volume)
                    self.volumeBeforeCancel = nil
                } else if case .failure(let error) = result {
                    self.activePath = nil
                    self.showMessage(localize("LiveAPI.BackgroundMusic.StartFailed", error.code, error.message))
                }
                self.refreshMusicControls()
            }
        }
        refreshMusicControls()
    }

    private func stopMusic() {
        guard let music, activePath != nil else { return }
        activePath = nil
        if isStartingMusic {
            volumeBeforeCancel = music.state.value.musicVolume
            music.setMusicVolume(0)
        }
        music.stopPlay()
        refreshMusicControls()
    }

    // MARK: - Playback state and controls

    private var playbackStatus: BackgroundMusicControlsView.Playback {
        if volumeBeforeCancel != nil { return .stopping }
        if isStartingMusic { return .loading }
        guard let state = music?.state.value, let activePath, state.playURL == activePath else { return .idle }
        switch state.playStatus {
        case .playing: return .playing
        case .paused: return .paused
        case .loading: return .loading
        default: return .idle
        }
    }

    private func refreshMusicControls() {
        guard let state = music?.state.value else { return }
        musicControls.showPlayback(
            playbackStatus, position: state.playProgress, duration: state.totalDuration,
            volume: volumeBeforeCancel ?? state.musicVolume)
    }

    override func setupControls() {
        title = localize("LiveAPI.Home.BackgroundMusic.Title")
        setupVideoLayout(controls: [message, musicControls], maxHeight: 0.65, overlayControls: true)
        musicControls.setTrackTitles(tracks.map { localize($0.title) })
        musicControls.onAction = { [weak self] in self?.handleMusicAction($0) }
    }
}
