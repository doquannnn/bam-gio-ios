import AVFAudio
import Foundation

/// Phát một tiếng tích ngắn mà không giành âm thanh của YouTube/Apple Music.
/// Dùng `.playback` để vẫn nghe được khi khoá màn hình hoặc bật Silent, còn
/// `.mixWithOthers` giữ nhạc app khác tiếp tục chạy song song.
@MainActor
final class CountdownAudio {
    private var player: AVAudioPlayer?
    private lazy var tickData = Self.makeTickWAV()

    func playTick(volume: Float) {
        guard volume > 0 else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let next = try AVAudioPlayer(data: tickData)
            // AVAudioPlayer dùng biên độ tuyến tính, trong khi tai người nghe theo
            // đường cong log. Uốn nhẹ để nửa thanh đã đủ rõ, nhưng vẫn tăng dần
            // đến mức tối đa và 0 tuyệt đối vẫn im lặng.
            next.volume = min(1, powf(min(1, max(0, volume)), 0.6))
            next.prepareToPlay()
            guard next.play() else {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                return
            }
            player = next

            Task { [weak self, weak next] in
                try? await Task.sleep(for: .milliseconds(150))
                guard let self, self.player === next else { return }
                self.player = nil
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        } catch {
            // Âm báo là tiện ích phụ; lỗi audio không được làm hỏng buổi tập.
        }
    }

    func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func makeTickWAV() -> Data {
        let sampleRate = 44_100
        let duration = 0.075
        let sampleCount = Int(Double(sampleRate) * duration)
        let dataBytes = sampleCount * MemoryLayout<Int16>.size
        var data = Data()

        data.append(contentsOf: "RIFF".utf8)
        append(UInt32(36 + dataBytes), to: &data)
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data) // PCM
        append(UInt16(1), to: &data) // mono
        append(UInt32(sampleRate), to: &data)
        append(UInt32(sampleRate * 2), to: &data)
        append(UInt16(2), to: &data)
        append(UInt16(16), to: &data)
        data.append(contentsOf: "data".utf8)
        append(UInt32(dataBytes), to: &data)

        for index in 0..<sampleCount {
            let time = Double(index) / Double(sampleRate)
            let attack = min(1, time / 0.006)
            let release = min(1, max(0, duration - time) / 0.025)
            let wave = sin(2 * Double.pi * 1_200 * time)
            // Chừa một chút headroom để tiếng tối đa rõ hơn mà không chạm ngưỡng vỡ.
            append(Int16(wave * attack * release * Double(Int16.max) * 0.95), to: &data)
        }
        return data
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
    }
}
