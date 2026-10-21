import AVFAudio
import Foundation
import os

/// Phát toàn bộ các mốc 3-2-1 trên một audio timeline liên tục. Một buffer im
/// lặng rất nhỏ chạy lặp để audio session không bị iOS treo giữa hai pha; các
/// tiếng tích được schedule sẵn theo host time và không phụ thuộc Timer nền.
///
/// iOS tự dừng engine khi audio session bị ngắt (cuộc gọi, Siri, app khác chiếm
/// âm thanh), khi phần cứng đổi cấu hình hoặc khi media services khởi động lại.
/// Khi đó `onNeedsRestart` báo cho store lên lịch lại theo thời gian còn lại;
/// nếu không, app mất âm thanh nền và có thể bị treo tới lần mở sau.
@MainActor
final class CountdownAudio {
    var onNeedsRestart: (() -> Void)?

    private var engine = AVAudioEngine()
    private var silencePlayer = AVAudioPlayerNode()
    private var tickPlayer = AVAudioPlayerNode()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: 44_100,
                                       channels: 2,
                                       interleaved: false)!
    private var configured = false
    private lazy var silenceBuffer = makeSilenceBuffer()
    private lazy var tickBuffer = makeTickBuffer()
    /// Buổi tập đang chạy nên audio phải chạy. Giữ nguyên khi lên lịch thất bại,
    /// vì lúc bị ngắt (cuộc gọi) `setActive` sẽ lỗi và cần thử lại khi hết gián
    /// đoạn. Chỉ `stop()` (tạm dừng/kết thúc) mới xoá.
    private var wantsPlayback = false
    private var observers: [NSObjectProtocol] = []
    private var engineObserver: NSObjectProtocol?

    init() {
        observeSession()
        observeEngine()
    }

    /// Lên lịch lại tiếng tích theo thời gian còn lại. Engine và vòng lặp im lặng
    /// chạy liên tục suốt buổi tập (kể cả khi âm lượng 0): app chỉ còn được chạy
    /// nền để gửi pha mới cho Live Activity khi audio session vẫn đang phát. Đổi pha
    /// chỉ thay hàng đợi tiếng tích; không dừng/khởi động lại engine ở nền, vì
    /// `engine.start()` từ nền có thể thất bại và để app bị treo tới lần mở sau.
    @discardableResult
    func schedule(offsets: [TimeInterval], volume: Float) -> Bool {
        wantsPlayback = true
        do {
            try startEngineIfNeeded()
            tickPlayer.stop()
            guard volume > 0 else {
                Log.audio.notice("Keep-alive only, ticks muted")
                return true
            }
            guard let tick = tickBuffer else { throw BufferError() }
            tickPlayer.volume = min(1, powf(min(1, volume), 0.6))
            let now = mach_absolute_time()
            for offset in offsets where offset >= 0.05 {
                let host = now + AVAudioTime.hostTime(forSeconds: offset)
                tickPlayer.scheduleBuffer(tick, at: AVAudioTime(hostTime: host))
            }
            tickPlayer.play()
            Log.audio.notice("Scheduled \(offsets.count) ticks")
            return true
        } catch {
            Log.audio.error("Schedule failed: \(error.localizedDescription, privacy: .public)")
            stopPlayers()
            return false
        }
    }

    func stop() {
        wantsPlayback = false
        stopPlayers()
        deactivate()
    }

    /// Audio đang chạy (có thể chỉ là vòng lặp im lặng giữ app sống ở nền).
    var isRunning: Bool { engine.isRunning && silencePlayer.isPlaying }

    private func startEngineIfNeeded() throws {
        guard !isRunning else { return }
        stopPlayers()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
        configureEngineIfNeeded()
        guard let silence = silenceBuffer else { throw BufferError() }
        engine.prepare()
        try engine.start()
        silencePlayer.scheduleBuffer(silence, at: nil, options: .loops)
        silencePlayer.play()
        Log.audio.notice("Engine started")
    }

    private func stopPlayers() {
        tickPlayer.stop()
        silencePlayer.stop()
        if engine.isRunning { engine.stop() }
    }

    private func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func requestRestart(_ reason: StaticString) {
        guard wantsPlayback else { return }
        Log.audio.notice("Restarting audio after \(reason, privacy: .public)")
        onNeedsRestart?()
    }

    // `queue: nil` rồi chuyển sang main bằng Task: AVAudioEngine/AVAudioSession
    // gửi thông báo từ queue nội bộ; chặn queue đó chờ main (đang start/stop
    // engine lúc đổi pha) có thể gây deadlock.
    private func observeSession() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        if #available(iOS 27.0, *) {
            observers.append(center.addObserver(forName: AVAudioSession.didBecomeInactiveNotification,
                                                object: session, queue: nil) { note in
                let context = note.userInfo?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext
                guard context?.source == .system else { return }
                Log.audio.notice("Session deactivated by system")
            })
            // Đồng hồ tập vẫn chạy nên luôn thử phát lại dù hệ thống khuyên gì;
            // session mixWithOthers không chặn âm thanh của app khác.
            observers.append(center.addObserver(forName: AVAudioSession.resumptionRecommendationNotification,
                                                object: session, queue: nil) { [weak self] note in
                let context = note.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
                let recommended = context?.recommendation == .shouldResume
                Task { @MainActor in
                    Log.audio.notice("Resumption recommended=\(recommended)")
                    self?.requestRestart("resumption")
                }
            })
        } else {
            observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                                object: session, queue: nil) { [weak self] note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let type = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
                Task { @MainActor in
                    switch type {
                    case .began: Log.audio.notice("Interruption began")
                    case .ended: self?.requestRestart("interruption")
                    default: break
                    }
                }
            })
        }
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: session, queue: nil) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // Mọi object audio cũ không còn dùng được (QA1749): dựng lại engine.
                self.rebuildEngine()
                self.requestRestart("media services reset")
            }
        })
    }

    private func observeEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        let observed = engine
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: observed, queue: nil) { [weak self] _ in
            Task { @MainActor in
                // Bỏ qua thông báo trễ của engine cũ đã bị thay sau media reset.
                guard let self, self.engine === observed, !self.engine.isRunning else { return }
                self.requestRestart("engine configuration change")
            }
        }
    }

    /// Không gọi gì trên engine cũ: sau khi media services reset nó đã hỏng.
    private func rebuildEngine() {
        engine = AVAudioEngine()
        silencePlayer = AVAudioPlayerNode()
        tickPlayer = AVAudioPlayerNode()
        configured = false
        observeEngine()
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

private struct BufferError: Error {}
