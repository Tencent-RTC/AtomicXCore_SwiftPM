import AVFAudio
import Combine
import Foundation

/// Reports changes to the audio environment. Each page decides how to respond.
final class AudioSessionObserver {
    enum Change {
        case routeChanged, outputDisconnected, availabilityChanged
    }

    private let outputPorts: () -> [AVAudioSession.Port]
    private var subscriptions = Set<AnyCancellable>()
    private var isInBackground = false
    private var isInterrupted = false

    init(
        outputPorts: @escaping () -> [AVAudioSession.Port] = {
            AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType)
        }
    ) {
        self.outputPorts = outputPorts
    }

    var hasHeadphones: Bool {
        let ports: Set<AVAudioSession.Port> = [.headphones, .bluetoothHFP, .bluetoothA2DP, .bluetoothLE, .usbAudio]
        return outputPorts().contains { ports.contains($0) }
    }

    var isAudioAvailable: Bool { !isInBackground && !isInterrupted }

    @MainActor
    func startObserving(_ onChange: @escaping (Change) -> Void) {
        guard subscriptions.isEmpty else { return }
        isInBackground = false
        isInterrupted = false
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main).sink { notification in
                // The headset may already be reconnected when the notification is delivered.
                let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                let removed = reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
                onChange(removed ? .outputDisconnected : .routeChanged)
            }.store(in: &subscriptions)

        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] notification in
                guard let self, let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else {
                    return
                }
                self.isInterrupted = type == AVAudioSession.InterruptionType.began.rawValue
                onChange(.availabilityChanged)
            }.store(in: &subscriptions)

        AppLifecycleObserver.observe { [weak self] background in
            self?.isInBackground = background
            onChange(.availabilityChanged)
        }.store(in: &subscriptions)
    }

    @MainActor
    func stopObserving() {
        subscriptions.removeAll()
    }
}
