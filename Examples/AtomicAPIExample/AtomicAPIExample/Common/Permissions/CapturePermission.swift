import AVFoundation

@MainActor
enum CapturePermission {
    static func requestDeviceAccess(_ media: AVMediaType) async -> String? {
        guard await requestAccess(for: media) else {
            let device = localize(media == .video ? "LiveAPI.Common.Camera" : "LiveAPI.Common.Microphone")
            return localize("LiveAPI.StartLive.PermissionMessage", device)
        }
        return nil
    }

    private static func requestAccess(for media: AVMediaType) async -> Bool {
        if AVCaptureDevice.authorizationStatus(for: media) == .notDetermined {
            return await AVCaptureDevice.requestAccess(for: media)
        }
        return AVCaptureDevice.authorizationStatus(for: media) == .authorized
    }

    static func request(_ completion: @escaping (_ camera: Bool, _ microphone: Bool) -> Void) -> Task<Void, Never> {
        Task {
            guard !Task.isCancelled else { return }
            let camera = await requestAccess(for: .video)
            guard !Task.isCancelled else { return }
            let microphone = await requestAccess(for: .audio)
            guard !Task.isCancelled else { return }
            completion(camera, microphone)
        }
    }
}
