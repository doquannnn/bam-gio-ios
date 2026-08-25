import Foundation
import Testing
@testable import BamGioCore

/// Các mốc `Date` dành cho Live Activity / Dynamic Island.
///
/// Bất biến đắt nhất ở đây: mốc KHÔNG được nhảy giữa hai lần sync. Widget trên
/// màn hình khoá tự đếm bằng `Text(timerInterval:)`, app không đụng vào; mỗi lần
/// mốc nhảy vô cớ là một lần ContentState đổi, mà ActivityKit thì bóp hạn mức
/// cập nhật.

private let three = Config(reps: 1, sets: 2, work: 5, restSet: 5, restRep: 0, prep: 0)
private let def = Config(reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10)

private func ms(_ d: Date) -> Int { Int((d.timeIntervalSince1970 * 1000).rounded()) }

@MainActor
@Suite("Mốc Date cho Live Activity")
struct LiveActivityDatesTests {

    @Test("đang chạy: mốc bất biến qua nhiều lần sync trong cùng một pha")
    func stableWithinPhase() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(three)
        engine.start()

        var seen = Set<String>()
        for step in [0, 137, 500, 900, 1200, 1500] {
            clock.advance(step)
            engine.sync()
            let s = engine.snapshot()
            seen.insert("\(ms(s.phaseStartDate!))|\(ms(s.phaseEndDate!))|\(ms(s.workoutEndDate))")
        }
        #expect(seen.count == 1, "mốc nhảy giữa các lần sync: \(seen)")
    }

    @Test("mốc khớp với số ms còn lại, và pauseDate rỗng khi đang chạy")
    func datesMatchRemaining() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(def)
        engine.start()

        var last = 0
        for advance in [0, 1, 999, 9_999, 100_000, 400_000, 624_999] {
            clock.advance(advance - last)
            last = advance
            engine.sync()
            let s = engine.snapshot()
            let nowMs = clock.now()
            #expect(ms(s.phaseEndDate!) - nowMs == s.phaseRemainMs)
            #expect(ms(s.workoutEndDate) - nowMs == s.totalRemainMs)
            #expect(ms(s.phaseEndDate!) - ms(s.phaseStartDate!) == s.phase!.durMs)
            #expect(s.pauseDate == nil)
        }
    }

    @Test("màn hình tắt 200 giây rồi tỉnh lại: mốc y nguyên")
    func survivesLongStall() {
        // Widget vẫn đếm đúng suốt lúc app bị treo. Lúc app tỉnh lại nó KHÔNG
        // được đẩy ContentState mới — nếu mốc đổi thì tức là đang đẩy vô ích.
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(def)
        engine.start()
        clock.advance(1000)
        engine.sync()
        let before = engine.snapshot()

        clock.advance(200_000)
        engine.sync()
        let after = engine.snapshot()

        #expect(ms(before.workoutEndDate) == ms(after.workoutEndDate))
        #expect(ms(before.workoutStartDate) == ms(after.workoutStartDate))
        #expect(before.phaseIndex != after.phaseIndex, "phải đã sang pha khác")
        #expect(ms(after.phaseEndDate!) - clock.now() == after.phaseRemainMs)
    }

    @Test("tạm dừng: đóng băng đúng chỗ, trục thời gian không dịch")
    func pauseFreezes() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(three)
        engine.start()
        clock.advance(2000)
        engine.sync()
        let running = engine.snapshot()

        engine.pause()
        let paused = engine.snapshot()

        #expect(ms(paused.workoutStartDate) == ms(running.workoutStartDate))
        #expect(paused.pauseDate.map(ms) == clock.now())
        #expect(paused.phaseRemainMs == 3000)
        #expect(ms(paused.phaseEndDate!) - ms(paused.pauseDate!) == paused.phaseRemainMs)

        // Đứng yên thì thời gian thực trôi bao nhiêu cũng không đổi mốc.
        clock.advance(45_000)
        #expect(ms(engine.snapshot().pauseDate!) == ms(paused.pauseDate!))
        #expect(ms(engine.snapshot().workoutEndDate) == ms(paused.workoutEndDate))
    }

    @Test("chạy tiếp: trục dịch đúng bằng quãng đã nghỉ, không hơn không kém")
    func resumeShiftsByPauseDuration() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(three)
        engine.start()
        clock.advance(2000)
        engine.sync()
        engine.pause()
        let paused = engine.snapshot()

        clock.advance(60_000)
        engine.start()
        let resumed = engine.snapshot()

        #expect(ms(resumed.workoutStartDate) - ms(paused.workoutStartDate) == 60_000)
        #expect(ms(resumed.phaseEndDate!) - ms(paused.phaseEndDate!) == 60_000)
        #expect(resumed.phaseRemainMs == 3000)
        #expect(resumed.pauseDate == nil)
        #expect(ms(resumed.phaseEndDate!) - clock.now() == 3000)
    }

    @Test("bỏ qua: pha mới bắt đầu ngay bây giờ, buổi tập kết thúc sớm đi")
    func skipRebasesTimeline() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(three) // tổng 15s
        engine.start()
        clock.advance(1000)
        engine.sync()

        engine.skip() // bỏ 4000ms còn lại của pha đầu

        let s = engine.snapshot()
        #expect(ms(s.phaseStartDate!) == clock.now())
        #expect(ms(s.phaseEndDate!) - clock.now() == s.phase!.durMs)
        #expect(s.totalRemainMs == 10_000)
        #expect(ms(s.workoutEndDate) - clock.now() == s.totalRemainMs)
    }

    @Test("xong: đóng băng ở vạch đích lý thuyết, không phải lúc phát hiện")
    func doneFreezesAtFinishLine() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(three)
        engine.start()
        let startedAt = clock.now()

        clock.advance(15_500) // phát hiện muộn 500ms
        engine.sync()

        let s = engine.snapshot()
        #expect(s.pauseDate.map(ms) == ms(s.workoutEndDate))
        #expect(ms(s.workoutEndDate) == startedAt + 15_000)
        #expect(s.totalRemainMs == 0)
        #expect(s.phaseRemainMs == 0)
    }

    @Test("sẵn sàng: đóng băng ở vạch xuất phát")
    func readyFreezesAtStartLine() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(three)

        let s = engine.snapshot()
        #expect(s.pauseDate.map(ms) == ms(s.workoutStartDate))
        #expect(ms(s.phaseStartDate!) == ms(s.workoutStartDate))
        #expect(ms(s.workoutEndDate) - ms(s.workoutStartDate) == s.totalMs)
    }

    @Test("phaseInterval / workoutInterval hợp lệ suốt cả buổi tập")
    func intervalsStayValid() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        engine.load(def)
        engine.start()

        var samples = 0
        for _ in 0..<1252 {
            engine.sync()
            let s = engine.snapshot()
            if let iv = s.phaseInterval {
                samples += 1
                #expect(iv.lowerBound <= iv.upperBound)
                #expect(ms(iv.upperBound) - ms(iv.lowerBound) == s.phase!.durMs)
            } else {
                #expect(s.phase == nil)
            }
            let wv = s.workoutInterval
            #expect(ms(wv.upperBound) - ms(wv.lowerBound) == s.totalMs)
            clock.advance(500)
        }
        #expect(samples > 1000)
    }

    @Test("lịch rỗng không có mốc pha")
    func emptyScheduleHasNoPhaseDates() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        let s = engine.snapshot() // chưa load gì
        #expect(s.phaseStartDate == nil)
        #expect(s.phaseEndDate == nil)
        #expect(s.phaseInterval == nil)
    }
}
