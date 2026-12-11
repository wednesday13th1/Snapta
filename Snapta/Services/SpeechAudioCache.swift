import Foundation
import AVFoundation
import CryptoKit

/// Local, bounded CAF cache for repeat/next-question playback. First playback never waits for this renderer.
@MainActor final class SpeechAudioCache {
    static let shared = SpeechAudioCache()
    private let synthesizer = AVSpeechSynthesizer()
    private var renderingID: UUID?
    private var currentUtterance: AVSpeechUtterance?
    private var completion: CheckedContinuation<Bool, Never>?
    private var writer: SpeechBufferWriter?
    private var timeout: Task<Void, Never>?
    private var busy = false
    private let root: URL
    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("SnaptaSpeech-v1", isDirectory: true)
        #if os(iOS)
        synthesizer.usesApplicationAudioSession = false
        #endif
        synthesizer.delegate = delegate
        try? FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
    }
    private lazy var delegate = CacheSpeechDelegate { [weak self] utterance in
        guard let self, utterance === currentUtterance else { return }; finish(false)
    }
    func key(_ plan: SpeechPlan) -> String {
        let value = [plan.text, plan.language, plan.voiceID, String(plan.rateScale), plan.ipa ?? "", String(plan.useSSML), String(plan.isBaseline), String(plan.voiceQuality), ProcessInfo.processInfo.operatingSystemVersionString, "pcm-leading60-v2"].joined(separator: "\u{0}")
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func cachedURL(for plan: SpeechPlan) -> URL? {
        let url = root.appendingPathComponent(key(plan) + ".caf")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    func invalidate(_ plan: SpeechPlan) { try? FileManager.default.removeItem(at: root.appendingPathComponent(key(plan) + ".caf")) }
    func prefetch(_ plans: [SpeechPlan]) async {
        guard !busy else { return }; busy = true; defer { busy = false }
        for plan in plans.prefix(4) {
            guard !Task.isCancelled else { return }
            if cachedURL(for: plan) != nil { continue }
            let id = UUID(); let temp = root.appendingPathComponent(id.uuidString + ".partial.caf")
            let writer = SpeechBufferWriter(url: temp, leadingSilence: plan.isBaseline ? 0 : 0.06); self.writer = writer; renderingID = id
            let success = await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    completion = continuation
                    timeout = Task { [weak self] in
                        do { try await Task.sleep(for: .seconds(20)) } catch { return }
                        guard let self, renderingID == id else { return }
                        synthesizer.stopSpeaking(at: .immediate); finish(false)
                    }
                    let utterance = plan.utterance(); currentUtterance = utterance
                    synthesizer.write(utterance) { [weak self] buffer in
                        guard let done = writer.append(buffer) else { return }
                        Task { @MainActor in guard let self, self.renderingID == id else { return }; self.finish(done) }
                    }
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    guard let self, renderingID == id else { return }
                    synthesizer.stopSpeaking(at: .immediate); finish(false)
                }
            }
            writer.close()
            if success && !Task.isCancelled {
                let destination = root.appendingPathComponent(key(plan) + ".caf")
                if !FileManager.default.fileExists(atPath: destination.path) { try? FileManager.default.moveItem(at: temp, to: destination) }
                evict()
            }
            try? FileManager.default.removeItem(at: temp)
        }
    }
    private func finish(_ success: Bool) {
        guard renderingID != nil else { return }
        renderingID = nil; currentUtterance = nil; writer?.close(); writer = nil; timeout?.cancel(); timeout = nil
        let continuation = completion; completion = nil; continuation?.resume(returning: success)
    }
    private func evict() {
        let files = ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.fileSizeKey, .creationDateKey])) ?? [])
            .filter { $0.pathExtension == "caf" && !$0.lastPathComponent.contains("partial") }
            .sorted { ((try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) }
        var bytes = 0
        for (index, file) in files.enumerated() {
            bytes += (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if index >= 12 || bytes > 12 * 1024 * 1024 { try? FileManager.default.removeItem(at: file) }
        }
    }
}

private final class SpeechBufferWriter: @unchecked Sendable {
    let url: URL
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var frames: AVAudioFramePosition = 0
    private var closed = false
    private let leadingSilence: Double
    init(url: URL, leadingSilence: Double) { self.url = url; self.leadingSilence = leadingSilence }
    /// nil=more buffers; Bool=terminal result. Never trim leading/trailing PCM samples.
    func append(_ buffer: AVAudioBuffer) -> Bool? {
        lock.lock(); defer { lock.unlock() }
        guard !closed, let pcm = buffer as? AVAudioPCMBuffer else { return false }
        if pcm.frameLength == 0 { file = nil; closed = true; return frames > 0 }
        do {
            if file == nil {
                file = try AVAudioFile(forWriting: url, settings: pcm.format.settings, commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
                let count = AVAudioFrameCount(pcm.format.sampleRate * leadingSilence)
                if count > 0, let silence = AVAudioPCMBuffer(pcmFormat: pcm.format, frameCapacity: count) {
                    silence.frameLength = count
                    for buffer in UnsafeMutableAudioBufferListPointer(silence.mutableAudioBufferList) {
                        if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
                    }
                    try file?.write(from: silence); frames += AVAudioFramePosition(count)
                }
            }
            try file?.write(from: pcm); frames += AVAudioFramePosition(pcm.frameLength)
            // Refuse unbounded/failed synthesis rather than cache truncated audio.
            if Double(frames) / pcm.format.sampleRate > 45 { file = nil; closed = true; return false }
            return nil
        } catch { file = nil; closed = true; return false }
    }
    func close() { lock.lock(); file = nil; closed = true; lock.unlock() }
}

private final class CacheSpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    let cancelled: @MainActor (AVSpeechUtterance) -> Void
    init(cancelled: @escaping @MainActor (AVSpeechUtterance) -> Void) { self.cancelled = cancelled }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { Task { @MainActor in cancelled(utterance) } }
}
