import AtomicXCore
import Combine
import UIKit

final class LiveStatisticsViewController: LiveHostViewController {
    private let pushStatisticsLabel = MetricsLabel(identifier: "statistics.push")
    private let liveSummaryLabel = MetricsLabel(identifier: "statistics.summary")
    private var statisticsSubscription: AnyCancellable?

    init(userID: String) {
        let content = UIStackView(arrangedSubviews: [
            Self.sectionTitle("LiveAPI.LiveStatistics.QualityTitle"), pushStatisticsLabel,
            Self.sectionTitle("LiveAPI.LiveStatistics.SummaryTitle"), liveSummaryLabel,
        ])
        content.axis = .vertical
        content.spacing = 6
        content.setCustomSpacing(16, after: pushStatisticsLabel)
        super.init(userID: userID, content: content)
    }

    required init?(coder: NSCoder) { fatalError("Use init(userID:)") }

    override func didStartLive() {
        super.didStartLive()
        let summary = LiveSummaryStore.create(liveID: liveID)
        statisticsSubscription = AtomicPusher.shared.state.subscribe()
            .combineLatest(summary.state.subscribe())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] push, summary in
                guard let self, push.pusherInfo.liveID == self.liveID else { return }
                self.refreshPushStatistics(push)
                self.refreshLiveSummary(summary.summaryData, totalViewerCount: push.totalViewerCount)
            }
    }

    override func stopLive(pushEnded: Bool = false) {
        statisticsSubscription = nil
        super.stopLive(pushEnded: pushEnded)
    }

    private func refreshPushStatistics(_ push: PusherState) {
        let unavailable = localize("LiveAPI.LiveStatistics.Unavailable")
        let connection: String
        switch push.networkState {
        case .CONNECTED: connection = localize("LiveAPI.LiveStatistics.Connected")
        case .CONNECTING: connection = localize("LiveAPI.LiveStatistics.Reconnecting")
        case .DISCONNECTED: connection = localize("LiveAPI.LiveStatistics.Disconnected")
        @unknown default: connection = unavailable
        }

        let stats = push.statistics
        let devices = DeviceStore.shared.state.value
        // The SDK starts with an all-zero sample, including the network measurements.
        let hasSample = stats.videoWidth > 0 || stats.audioBitrate > 0 || stats.rtt > 0 || stats.packetLossRate > 0
        let hasLiveStats = push.networkState == .CONNECTED && hasSample
        let hasVideo = hasLiveStats && devices.cameraStatus == .on && stats.videoWidth > 0 && stats.videoHeight > 0
        let hasAudio = hasLiveStats && devices.microphoneStatus == .on

        pushStatisticsLabel.rows = localize(
            "LiveAPI.LiveStatistics.Push", connection,
            hasVideo
                ? localize("LiveAPI.LiveStatistics.Resolution", String(stats.videoWidth), String(stats.videoHeight))
                : unavailable,
            hasVideo ? localize("LiveAPI.LiveStatistics.FrameRate", stats.videoFps.formatted()) : unavailable,
            hasVideo ? localize("LiveAPI.LiveStatistics.Bitrate", stats.videoBitrate.formatted()) : unavailable,
            hasAudio ? localize("LiveAPI.LiveStatistics.Bitrate", stats.audioBitrate.formatted()) : unavailable,
            hasLiveStats ? localize("LiveAPI.LiveStatistics.Latency", stats.rtt.formatted()) : unavailable,
            hasLiveStats ? localize("LiveAPI.LiveStatistics.Loss", stats.packetLossRate.formatted()) : unavailable)
    }

    private func refreshLiveSummary(_ data: LiveSummaryData, totalViewerCount: Int) {
        // In 5.4.0 the live summary reports viewers online. The pusher reports cumulative viewers.
        liveSummaryLabel.rows = localize(
            "LiveAPI.LiveStatistics.Summary", data.totalViewers.formatted(), totalViewerCount.formatted(),
            data.totalLikesReceived.formatted(), data.totalGiftsSent.formatted(), data.totalMessageSent.formatted())
    }

    // MARK: - Layout

    override func setupControls() {
        super.setupControls()
        title = localize("LiveAPI.Home.LiveStatistics.Title")
    }

    private static func sectionTitle(_ key: String) -> UILabel {
        let label = UILabel()
        label.text = localize(key)
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.accessibilityTraits.insert(.header)
        return label
    }
}
