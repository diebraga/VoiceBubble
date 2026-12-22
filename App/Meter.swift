import AVFoundation

final class Meter {
    private var engine: AVAudioEngine?
    private var id = UUID()
    var volume: Float = 0
    private var lastSpeech: TimeInterval?
    private var lastSample: TimeInterval = 0
    func quiet(for seconds: Double) -> Bool {
        guard let lastSpeech, seconds > 0 else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        return now - lastSample < 0.5 && now - lastSpeech >= seconds
    }
    func start() {
        stop()
        let key = id
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                guard granted, key == self.id else { return }
                let audio = AVAudioEngine()
                let input = audio.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.channelCount > 0, format.sampleRate > 0 else { return }
                input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
                    guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
                    let samples = UnsafeBufferPointer(start: data, count: Int(buffer.frameLength))
                    let rms = sqrt(samples.reduce(Float.zero) { $0 + $1 * $1 } / Float(samples.count))
                    DispatchQueue.main.async {
                        guard self.id == key else { return }
                        self.volume = min(1, rms * 12)
                        self.lastSample = ProcessInfo.processInfo.systemUptime
                        if rms > 0.018 { self.lastSpeech = self.lastSample }
                    }
                }
                self.engine = audio
                do { try audio.start() } catch { self.stop() }
            }
        }
    }
    func stop() {
        id = UUID()
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        lastSpeech = nil
        volume = 0
    }
}
