import Foundation
import AVFoundation

/// Run on macOS with the production Apple-only speech policy/cache. No speaker playback or external service.
/// Output is for A/B listening; PCM metrics do not prove pronunciation, prosody, or iPhone latency.
@main struct RenderSpeechComparison {
    @MainActor static func main() async throws {
        let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/snapta-speech-comparison", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let cacheRoot = output.appendingPathComponent("cache-" + UUID().uuidString, isDirectory: true)
        let cache = SpeechAudioCache(root: cacheRoot)
        let voices = SpeechPolicy.availableVoices()
        let cases = [
            ("ja-word", "朝露", "あさつゆ", "朝露", "ja-JP", 0.9),
            ("ja-meaning", "反射", "光がものに当たって、はね返ること。", "光がものに当たって、はね返ること。", "ja-JP", 1.0),
            ("en-word", "reflection", "reflection", "reflection", "en-US", 0.9)
        ]
        var report: [[String: Any]] = []
        for item in cases {
            guard let old = AVSpeechSynthesisVoice(language: "ja-JP"),
                  let current = SpeechPolicy.select(voices, language: item.4, preferredID: nil) else {
                report.append(["case":item.0,"status":"No available target-language Apple voice"]);continue
            }
            let before = SpeechPlan(text: item.2, language: "ja-JP", voiceID: old.identifier, rateScale: item.5, isBaseline: true, voiceQuality: Int(old.quality.rawValue))
            let after = SpeechPlan(text: item.3, language: item.4, voiceID: current.id, rateScale: 0.875, voiceQuality: current.quality)
            for (label, plan) in [("before",before),("after",after)] {
                let start = ContinuousClock.now
                await cache.prefetch([plan])
                let elapsed = start.duration(to: .now)
                guard let url = cache.cachedURL(for: plan) else {
                    report.append(["case":item.0,"variant":label,"status":"Synthesis unavailable/failed; no fabricated audio"]);continue
                }
                let destination = output.appendingPathComponent(item.0 + "-" + label + ".wav")
                let stats = try exportWAV(source: url, destination: destination)
                report.append(["case":item.0,"word":item.1,"variant":label,"input":plan.text,"language":plan.language,"voiceID":plan.voiceID,"voiceName":AVSpeechSynthesisVoice(identifier:plan.voiceID)?.name ?? "unknown","quality":Int(AVSpeechSynthesisVoice(identifier:plan.voiceID)?.quality.rawValue ?? 1),"rateScale":plan.rateScale,"synthesisMilliseconds":Double(elapsed.components.seconds)*1000+Double(elapsed.components.attoseconds)/1e15,"wav":destination.lastPathComponent,"pcm":stats,"note":"Mac render, not iPhone listening or physical output latency. Reading/accent not verified."])
            }
            if item.0 == "ja-meaning" {
                for rate in [0.75, 0.85, 0.9, 1.15] {
                    var sweep = after; sweep.rateScale = rate
                    await cache.prefetch([sweep])
                    if let url = cache.cachedURL(for: sweep) {
                        let name = "ja-meaning-rate-" + String(Int((rate * 100).rounded())) + ".wav"
                        let stats = try exportWAV(source: url, destination: output.appendingPathComponent(name))
                        report.append(["case":"rate-sweep","rateScale":rate,"voiceName":current.name,"pcm":stats,"wav":name,"note":"Listening validation needed; 87.5% is the initial midpoint, not a proven optimum."])
                    }
                }
                var ssml = after;ssml.useSSML = true
                let supported = AVSpeechUtterance(ssmlRepresentation:ssml.ssml) != nil
                if supported {
                    await cache.prefetch([ssml])
                    if let url = cache.cachedURL(for:ssml) { _ = try exportWAV(source:url,destination:output.appendingPathComponent("ja-meaning-ssml.wav")) }
                }
                report.append(["case":"ssml","parserAccepted":supported,"audioCreated":FileManager.default.fileExists(atPath:output.appendingPathComponent("ja-meaning-ssml.wav").path),"note":"Experimental; default disabled pending listening validation."])
            }
        }
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted,.sortedKeys])
        try data.write(to: output.appendingPathComponent("comparison.json"), options:.atomic)
        print(String(data:data,encoding:.utf8)!)
    }
    static func exportWAV(source:URL,destination:URL) throws -> [String:Any] {
        let input = try AVAudioFile(forReading:source)
        guard let buffer = AVAudioPCMBuffer(pcmFormat:input.processingFormat, frameCapacity:4096) else { throw NSError(domain:"SpeechComparison",code:1) }
        let settings:[String:Any] = [AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:input.processingFormat.sampleRate,AVNumberOfChannelsKey:input.processingFormat.channelCount,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false]
        let file = try AVAudioFile(forWriting:destination,settings:settings,commonFormat:buffer.format.commonFormat,interleaved:buffer.format.isInterleaved)
        var peak:Float = 0;var squares:Double = 0;var frames:AVAudioFramePosition = 0
        // Audio reads can return fewer frames than capacity; drain to EOF rather than dropping the final chunk.
        while true {
            buffer.frameLength = 0
            var reachedEOF = false
            do { try input.read(into:buffer, frameCount:buffer.frameCapacity) }
            catch {
                let failure = error as NSError
                // Core Audio may return eofErr together with the final partial buffer.
                guard failure.domain == NSOSStatusErrorDomain && failure.code == -39 else { throw error }
                reachedEOF = true
            }
            if buffer.frameLength == 0 { break }
            try file.write(from:buffer);frames += AVAudioFramePosition(buffer.frameLength)
            if let samples = buffer.floatChannelData {
                for channel in 0..<Int(buffer.format.channelCount) { for frame in 0..<Int(buffer.frameLength) { let value = samples[channel][frame];peak=max(peak,abs(value));squares+=Double(value*value) } }
            }
            if reachedEOF { break }
        }
        guard frames > 0 else { throw NSError(domain:"SpeechComparison",code:2) }
        return ["frames":frames,"sourceDeclaredFrames":input.length,"sampleRate":buffer.format.sampleRate,"duration":Double(frames)/buffer.format.sampleRate,"peak":peak,"rms":sqrt(squares/max(1,Double(frames)*Double(buffer.format.channelCount))),"framesTrimmed":0]

    }
}
