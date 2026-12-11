import AVFoundation
import Combine

/// One audible speech owner across game and preview. In-app effects/music register their base volume here.
@MainActor final class SpeechAudioCoordinator {
    static let shared = SpeechAudioCoordinator()
    private weak var owner: JapaneseSpeechService?
    private let players = NSMapTable<AVAudioPlayer, NSNumber>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    private var releaseTask: Task<Void, Never>?
    private(set) var isDucking = false
    #if os(iOS)
    private var previousSession: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    private var notifications: [NSObjectProtocol] = []
    private init() {
        notifications.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            guard let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, value == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor in self?.owner?.stop() }
        })
        notifications.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            guard let value = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt, value == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            Task { @MainActor in self?.owner?.stop() }
        })
    }
    #else
    private init() {}
    #endif
    func register(_ player: AVAudioPlayer, baseVolume: Float) {
        players.setObject(NSNumber(value: baseVolume), forKey: player)
        player.volume = baseVolume * (isDucking ? 0.18 : 1)
    }
    func claim(_ service: JapaneseSpeechService) {
        if let owner, owner !== service { owner.stop() }
        owner = service
    }
    func begin(_ service: JapaneseSpeechService) throws {
        if let owner, owner !== service { owner.stop() }
        releaseTask?.cancel(); releaseTask = nil
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        if previousSession == nil { previousSession = (session.category, session.mode, session.categoryOptions) }
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch { releaseSession(); throw error }
        #endif
        owner = service; isDucking = true; updateVolumes()
    }
    func end(_ service: JapaneseSpeechService) {
        guard owner === service else { return }; owner = nil
        releaseTask?.cancel()
        // Keep the route alive briefly after didFinish; do not deactivate underneath the last audio samples.
        releaseTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            guard let self, owner == nil else { return }
            releaseSession()
        }
    }
    private func releaseSession() {
        isDucking = false; updateVolumes()
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        if let previousSession {
            try? session.setCategory(previousSession.0, mode: previousSession.1, options: previousSession.2)
            self.previousSession = nil
        }
        #endif
    }
    private func updateVolumes() {
        for player in players.keyEnumerator().allObjects.compactMap({ $0 as? AVAudioPlayer }) {
            let base = players.object(forKey: player)?.floatValue ?? 1
            player.setVolume(base * (isDucking ? 0.18 : 1), fadeDuration: 0.08)
        }
    }
}
