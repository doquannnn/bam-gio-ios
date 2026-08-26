import AVFoundation
import os
import BamGioCore

/// Tiếng bíp bằng sóng sin/vuông tự sinh — không có file âm thanh nào.
/// Cổng sang từ `src/js/audio.js`, giữ nguyên tần số, độ dài và tiết tấu.
///
/// ĐÁNH ĐỔI CỦA BẢN WEB ĐÃ BIẾN MẤT. `audio.js` phải bắt người dùng chọn giữa
/// "nghe nhạc app khác" và "bíp kêu cả khi gạt Silent", vì WebKit ánh xạ
/// 'transient'/'ambient' về AmbientSound và 'playback' về MediaPlayback, không
/// mở ra tổ hợp Playback + mixWithOthers.
///
/// AVAudioSession thì mở. `.playback` + `.mixWithOthers` cho cả hai cùng lúc:
/// bỏ qua công tắc Silent VÀ không cắt nhạc của app khác. Nên `mixWithOthers`
/// ở đây chỉ còn là sở thích, không phải một sự đánh đổi nữa.
@MainActor
final class AudioService {
    private let log = Logger(subsystem: "com.doquan.bamgio", category: "audio")

    /// Tắt tiếng hoàn toàn.
    var isMuted = false
    /// Cho nhạc app khác chạy tiếp. Mặc định BẬT, như bản PWA.
    var mixWithOthers = true {
        didSet { applySession() }
    }

    private let engine = AVAudioEngine()
    /// Node phát tiếng bíp.
    private let beeper = AVAudioPlayerNode()
    /// Node phát vòng im lặng giữ app sống — xem `startKeepAlive()`.
    ///
    /// PHẢI là node RIÊNG. Một `AVAudioPlayerNode` phát các buffer nối đuôi
    /// nhau chứ không trộn; nhét vòng lặp vô tận vào chung node với tiếng bíp
    /// là mọi tiếng bíp xếp sau nó và không bao giờ tới lượt.
    private let keeper = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var started = false
    private var keepAliveOn = false

    /// Một nốt trong chuỗi bíp.
    private struct Note {
        let freq: Double
        let dur: Double
        var delay: Double = 0
        var square: Bool = false
        var vol: Double = 0.4
    }

    // MARK: - audio session

    /// Đặt category theo lựa chọn hiện tại.
    ///
    /// Gọi được ngay lúc mở app — chỉ đặt category chứ không kích hoạt session,
    /// nên mở app không cắt nhạc người ta đang nghe. Gọi lại mỗi khi công tắc đổi.
    func applySession() {
        let session = AVAudioSession.sharedInstance()
        // .playback: bỏ qua công tắc Silent, và cùng với background mode `audio`
        // thì giữ tiến trình sống lúc khoá máy — điều kiện cần cho Live Activity.
        let options: AVAudioSession.CategoryOptions = mixWithOthers ? [.mixWithOthers] : []
        do {
            try session.setCategory(.playback, mode: .default, options: options)
            log.info("""
                audio session: category=\(session.category.rawValue, privacy: .public) \
                mixWithOthers=\(session.categoryOptions.contains(.mixWithOthers), privacy: .public)
                """)
        } catch {
            // Không đáng để làm vỡ buổi tập. Mất tiếng còn hơn mất bộ đếm.
            log.error("đặt audio session hỏng: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Kích hoạt session và khởi động engine. Gọi khi bắt đầu chạy bộ đếm.
    func activate() {
        applySession()
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            log.error("kích hoạt session hỏng: \(error.localizedDescription, privacy: .public)")
        }
        startEngine()
    }

    private func startEngine() {
        guard !started else { return }
        for node in [beeper, keeper] {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        do {
            try engine.start()
            beeper.play()
            started = true
        } catch {
            log.error("engine không chạy: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - giữ app sống lúc khoá máy

    /// Phát một vòng im lặng, lặp vô tận, suốt buổi tập.
    ///
    /// LÝ DO — đã đo trên iPhone thật, đừng gỡ: `UIBackgroundModes = audio` chỉ
    /// giữ tiến trình sống khi app THẬT SỰ đang phát tiếng. App này bíp vài lần
    /// rồi im, nên iOS thu quyền chạy nền lại giữa chừng. Hậu quả không phải là
    /// sai giờ — `Engine` tính từ đồng hồ thực nên mở lên là đúng ngay — mà là
    /// Live Activity đứng hình: con số vẫn đếm vì hệ thống tự đếm, nhưng nhãn
    /// pha kẹt ở pha cũ rồi nằm luôn ở 0:00.
    ///
    /// Im lặng ở đây là im lặng số (toàn mẫu 0), lại đi kèm `.mixWithOthers`,
    /// nên không đè lên nhạc app khác và không làm nhạc nhỏ đi.
    ///
    /// KHÔNG phụ thuộc `isMuted`: tắt tiếng là tắt tiếng bíp, không phải cho
    /// phép Live Activity sai.
    func startKeepAlive() {
        startEngine()
        guard started, !keepAliveOn, let silence = silentBuffer() else { return }
        keeper.scheduleBuffer(silence, at: nil, options: .loops)
        keeper.play()
        keepAliveOn = true
        log.info("keep-alive: bật")
    }

    /// Thôi giữ. Gọi khi tạm dừng, đặt lại, hoặc xong buổi — hết buổi tập thì
    /// không có lý do gì bắt máy chạy tiếp.
    func stopKeepAlive() {
        guard keepAliveOn else { return }
        keeper.stop()
        keepAliveOn = false
        log.info("keep-alive: tắt")
    }

    /// Một giây toàn mẫu 0.
    private func silentBuffer() -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let out = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) { out[i] = 0 }
        return buffer
    }

    // MARK: - các tiếng bíp

    /// Bíp đếm ngược 3-2-1.
    func countdown() {
        play([Note(freq: 880, dur: 0.09, square: true, vol: 0.32)])
    }

    /// Chuông báo đổi pha. Vào hiệp tập thì gắt và cao để nghe rõ giữa phòng gym.
    func phaseChange(_ kind: PhaseKind) {
        switch kind {
        case .work:
            play([
                Note(freq: 1175, dur: 0.12, square: true, vol: 0.45),
                Note(freq: 1568, dur: 0.22, delay: 0.14, square: true, vol: 0.45),
            ])
        case .prep:
            play([Note(freq: 784, dur: 0.18, vol: 0.42)])
        case .restSet, .restRep:
            play([Note(freq: 523, dur: 0.3, vol: 0.5)])
        }
    }

    /// Ba nốt đi lên khi xong cả buổi.
    func finished() {
        play([
            Note(freq: 784, dur: 0.15, vol: 0.5),
            Note(freq: 988, dur: 0.15, delay: 0.17, vol: 0.5),
            Note(freq: 1319, dur: 0.42, delay: 0.34, vol: 0.55),
        ])
    }

    // MARK: - sinh sóng

    /// Trộn cả chuỗi nốt vào MỘT buffer rồi phát một lần.
    /// Nhờ vậy khỏi phải tính `AVAudioTime` để hoãn từng nốt.
    private func play(_ notes: [Note]) {
        guard !isMuted, !notes.isEmpty else { return }
        startEngine()
        guard started, let buffer = render(notes) else { return }
        beeper.scheduleBuffer(buffer, at: nil, options: [])
        if !beeper.isPlaying { beeper.play() }
    }

    private func render(_ notes: [Note]) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let tail = 0.05
        let total = (notes.map { $0.delay + $0.dur }.max() ?? 0) + tail
        let frames = AVAudioFrameCount(total * rate)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let out = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = frames

        for i in 0..<Int(frames) { out[i] = 0 }

        for note in notes {
            let start = Int(note.delay * rate)
            let count = Int(note.dur * rate)
            guard count > 0 else { continue }
            for i in 0..<count {
                let idx = start + i
                guard idx < Int(frames) else { break }
                let t = Double(i) / rate
                let phase = 2 * Double.pi * note.freq * t
                let wave = note.square ? (sin(phase) >= 0 ? 1.0 : -1.0) : sin(phase)
                out[idx] += Float(wave * envelope(t: t, dur: note.dur, vol: note.vol))
            }
        }
        return buffer
    }

    /// Bao biên độ bằng ramp mũ để không nghe thấy tiếng "cạch" đầu/cuối nốt —
    /// đúng như `exponentialRampToValueAtTime` bên Web Audio.
    private func envelope(t: Double, dur: Double, vol: Double) -> Double {
        let floorLevel = 0.0001
        let attack = 0.015
        if t < attack {
            return floorLevel * pow(vol / floorLevel, t / attack)
        }
        let k = (t - attack) / max(dur - attack, 0.0001)
        return vol * pow(floorLevel / vol, min(k, 1))
    }
}
