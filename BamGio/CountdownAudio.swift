import AVFAudio
import Foundation

/// Phát toàn bộ các mốc 3-2-1 trên một audio timeline liên tục. Một buffer im
/// lặng rất nhỏ chạy lặp để audio session không bị iOS treo giữa hai pha; các
/// tiếng tích được schedule sẵn theo host time và không phụ thuộc Timer nền.
@MainActor
final class CountdownAudio {
    private let engine = AVAudioEngine()
    private let silencePlayer = AVAudioPlayerNode()
    private let tickPlayer = AVAudioPlayerNode()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: 44_100,
                                       channels: 2,
                                       interleaved: false)!
    private var configured = false

    @discardableResult
    func schedule(offsets: [TimeInterval], volume: Float) -> Bool {
        stop()
        guard volume > 0 else { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            configureEngineIfNeeded()

            guard let silence = makeSilenceBuffer(), let tick = makeTickBuffer() else { return false }
            silencePlayer.scheduleBuffer(silence, at: nil, options: .loops)
            tickPlayer.volume = min(1, powf(min(1, max(0, volume)), 0.6))

            let startDelay = 0.1
            let startHost = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: startDelay)
            for offset in offsets where offset >= 0.05 {
                let host = startHost + AVAudioTime.hostTime(forSeconds: offset)
                tickPlayer.scheduleBuffer(tick, at: AVAudioTime(hostTime: host))
            }

            engine.prepare()
            try engine.start()
            silencePlayer.play(at: AVAudioTime(hostTime: startHost))
            tickPlayer.play()
            return true
        } catch {
            stop()
            return false
        }
    }

    func stop() {
        tickPlayer.stop()
        silencePlayer.stop()
        if engine.isRunning { engine.stop() }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func configureEngineIfNeeded() {
        guard !configured else { return }
        engine.attach(silencePlayer)
        engine.attach(tickPlayer)
        engine.connect(silencePlayer, to: engine.mainMixerNode, format: format)
        engine.connect(tickPlayer, to: engine.mainMixerNode, format: format)
        configured = true
    }

    private func makeSilenceBuffer() -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        for channel in 0..<Int(format.channelCount) {
            buffer.floatChannelData?[channel].initialize(repeating: 0, count: Int(frames))
        }
        return buffer
    }

    private func makeTickBuffer() -> AVAudioPCMBuffer? {
        let duration = 0.11
        let frames = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        for index in 0..<Int(frames) {
            let time = Double(index) / format.sampleRate
            let attack = min(1, time / 0.004)
            let release = min(1, max(0, duration - time) / 0.035)
            let fundamental = sin(2 * Double.pi * 1_050 * time)
            let harmonics = 0.55 * sin(2 * Double.pi * 2_100 * time)
                + 0.25 * sin(2 * Double.pi * 3_150 * time)
            let sample = Float(tanh((fundamental + harmonics) * 1.35) * attack * release * 0.995)
            for channel in 0..<Int(format.channelCount) {
                buffer.floatChannelData?[channel][index] = sample
            }
        }
        return buffer
    }
}
