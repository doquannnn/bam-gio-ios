import Testing
@testable import BamGioCore

/// Một hiệp 5 giây, không chuẩn bị, không nghỉ.
private let onePhase = Config(reps: 1, sets: 1, work: 5, restSet: 0, restRep: 0, prep: 0)
/// work 5s → nghỉ 5s → work 5s, tổng 15s.
private let threePhases = Config(reps: 1, sets: 2, work: 5, restSet: 5, restRep: 0, prep: 0)

@MainActor
private func setup(_ cfg: Config = onePhase) -> (clock: FakeClock, engine: Engine, log: EventLog) {
    let clock = FakeClock()
    let engine = Engine(now: clock.now)
    let log = EventLog(engine)
    engine.load(cfg)
    return (clock, engine, log)
}

@MainActor
@Suite("Bộ đếm")
struct EngineTests {

    // MARK: - trạng thái

    @Test("sau load: sẵn sàng ở mốc 0")
    func readyAfterLoad() {
        let (_, engine, _) = setup()
        let s = engine.snapshot()
        #expect(s.status == .ready)
        #expect(s.elapsedMs == 0)
        #expect(s.phaseIndex == 0)
        #expect(s.totalMs == 5000)
    }

    @Test("start chuyển sang running và báo pha đầu tiên")
    func startAnnouncesFirstPhase() {
        let (_, engine, log) = setup()
        engine.start()
        #expect(engine.snapshot().status == .running)
        #expect(log.phase == [0], "phải bíp đúng một lần cho pha mở màn")
    }

    @Test("start hai lần liên tiếp không báo pha thêm lần nữa")
    func doubleStartIsIdempotent() {
        let (_, engine, log) = setup()
        engine.start()
        engine.start()
        #expect(log.phase == [0])
    }

    @Test("start không có tác dụng khi đã xong")
    func startAfterDoneDoesNothing() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(5000)
        engine.sync()
        #expect(engine.snapshot().status == .done)
        engine.start()
        #expect(engine.snapshot().status == .done)
    }

    // MARK: - đếm giờ

    @Test("sync tính lại giờ từ đồng hồ thực")
    func syncReadsWallClock() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(1234)
        engine.sync()
        #expect(engine.snapshot().elapsedMs == 1234)
    }

    @Test("màn hình tắt / app xuống nền: một lần sync vẫn ra đúng giờ")
    func survivesBackgrounding() {
        // Đây là bài test bảo vệ cách tính giờ. Nếu ai đó đổi engine sang kiểu
        // cộng dồn `elapsed += 100` mỗi tick thì bài này sẽ đỏ, vì suốt 200 giây
        // không có tick nào chạy — hệ điều hành đã bóp Timer khi app ở nền.
        let cfg = Config(reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10)
        let (clock, engine, log) = setup(cfg)
        engine.start()
        log.phase.removeAll()

        clock.advance(200_000) // 200 giây không có một tick nào
        engine.sync()

        let s = engine.snapshot()
        #expect(s.elapsedMs == 200_000)
        #expect(s.phaseIndex == Schedule.build(cfg).phaseIndex(at: 200_000))
        #expect(log.phase.count == 1,
                "chỉ báo pha đang đứng, không dội lại các pha đã lướt qua")
    }

    @Test("không bao giờ vượt quá tổng thời gian")
    func neverExceedsTotal() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(999_999)
        engine.sync()
        let s = engine.snapshot()
        #expect(s.elapsedMs == s.totalMs)
        #expect(s.totalRemainMs == 0)
        #expect(s.totalFraction == 1)
    }

    // MARK: - bíp đếm ngược

    @Test("bíp đúng 3-2-1, mỗi giây một lần")
    func countsDownOnce() {
        let (clock, engine, log) = setup(onePhase)
        engine.start()
        runFor(engine, clock, 5000)
        #expect(log.countdown == [3, 2, 1])
    }

    @Test("mỗi pha có bộ đếm ngược riêng")
    func countdownPerPhase() {
        let (clock, engine, log) = setup(threePhases)
        engine.start()
        runFor(engine, clock, 15_000)
        #expect(log.countdown == [3, 2, 1, 3, 2, 1, 3, 2, 1])
        #expect(log.phase == [0, 1, 2], "báo pha đúng một lần mỗi lần chuyển")
    }

    @Test("chuyển pha xảy ra đúng tại mốc giao")
    func switchesExactlyAtBoundary() {
        let (clock, engine, log) = setup(threePhases)
        engine.start()
        clock.advance(4999)
        engine.sync()
        #expect(log.phase == [0])
        clock.advance(1)
        engine.sync()
        #expect(log.phase == [0, 1])
    }

    // MARK: - tạm dừng

    @Test("pause chốt giờ và không đếm tiếp")
    func pauseFreezesTime() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(2000)
        engine.sync()
        engine.pause()

        clock.advance(60_000) // đi pha cà phê
        engine.sync()

        let s = engine.snapshot()
        #expect(s.status == .paused)
        #expect(s.elapsedMs == 2000)
    }

    @Test("resume chạy tiếp từ chỗ dừng, không nuốt cũng không cộng thêm")
    func resumeContinues() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(2000)
        engine.sync()
        engine.pause()
        clock.advance(60_000)

        engine.start() // tiếp tục
        clock.advance(1000)
        engine.sync()

        #expect(engine.snapshot().elapsedMs == 3000)
    }

    @Test("resume không bíp lại pha đang dở")
    func resumeDoesNotReannouncePhase() {
        let (clock, engine, log) = setup()
        engine.start()
        clock.advance(1000)
        engine.sync()
        engine.pause()
        log.phase.removeAll()
        engine.start()
        #expect(log.phase.isEmpty)
    }

    @Test("tạm dừng rồi chạy tiếp trong 3 giây cuối KHÔNG bíp lại giây đó")
    func resumeDoesNotRepeatCountdown() {
        // Lỗi cũ: start() xoá khoá chống bíp trùng kể cả khi chỉ là chạy tiếp,
        // nên đếm ngược nghe thành 3-2-2-1.
        let (clock, engine, log) = setup() // một pha 5 giây
        engine.start()
        clock.advance(3000)
        engine.sync() // còn 2s → bíp "2"
        #expect(log.countdown == [2])

        engine.pause()
        engine.start()
        engine.sync() // cùng mốc thời gian, vừa chạy tiếp

        #expect(log.countdown == [2], "không được kêu lại tiếng bíp của giây 2")
    }

    // MARK: - pause phải chốt luôn PHA, không chỉ chốt giờ

    @Test("pause chốt luôn pha: bấm dừng sau khi đã qua ranh giới pha")
    func pauseCommitsPhase() {
        // Lỗi cũ: pause() cập nhật elapsed nhưng để nguyên phaseIndex của nhịp
        // vẽ trước. sync() lại từ chối chạy khi không running, nên màn hình
        // ĐÓNG BĂNG ở pha cũ suốt lúc tạm dừng.
        let (clock, engine, _) = setup(threePhases) // work 0–5s | rest 5–10s | work 10–15s
        engine.start()
        clock.advance(4900)
        engine.sync() // nhịp vẽ cuối cùng, vẫn đang ở pha 0

        clock.advance(150) // 5.05s — đã qua ranh giới, nhịp vẽ kế chưa kịp chạy
        engine.pause() // ngón tay bấm "Tạm dừng" đúng khe này

        let s = engine.snapshot()
        #expect(s.phaseIndex == 1, "phải nhận ra đã sang pha nghỉ")
        #expect(s.phase?.kind == .restSet)
        #expect(s.phaseRemainMs == 4950)
        #expect(s.phaseFraction > 0.9, "vòng tròn phải gần đầy, không phải rỗng")
    }

    @Test("pause chốt pha kể cả khi vòng lặp vẽ bị treo lâu (màn hình tắt)")
    func pauseCommitsPhaseAfterLongStall() {
        let (clock, engine, _) = setup(threePhases)
        engine.start()
        clock.advance(1000)
        engine.sync()

        clock.advance(11_000) // 12s — màn hình tắt, Timer bị bóp
        engine.pause()

        let s = engine.snapshot()
        #expect(s.elapsedMs == 12_000)
        #expect(s.phaseIndex == 2, "phải nhảy thẳng tới pha đang thực sự diễn ra")
        #expect(s.phaseRemainMs == 3000)
    }

    @Test("pause không bắn sự kiện pha (không kêu chuông lúc bấm dừng)")
    func pauseIsSilent() {
        let (clock, engine, log) = setup(threePhases)
        engine.start()
        clock.advance(1000)
        engine.sync()
        log.phase.removeAll()

        clock.advance(11_000)
        engine.pause()

        #expect(log.phase.isEmpty, "đổi pha ngầm lúc tạm dừng thì không được báo")
    }

    @Test("bấm dừng sau khi đã qua vạch đích thì tính là hoàn thành")
    func pausePastFinishCompletes() {
        let (clock, engine, log) = setup(threePhases) // tổng 15s
        engine.start()
        clock.advance(14_900)
        engine.sync()

        clock.advance(200) // 15.1s — đã hết bài, nhịp vẽ kế chưa chạy
        engine.pause()

        #expect(engine.snapshot().status == .done)
        #expect(engine.snapshot().elapsedMs == 15_000)
        #expect(log.done == 1)
    }

    // MARK: - bỏ qua

    @Test("skip nhảy tới đầu pha kế tiếp")
    func skipJumpsToNextPhase() {
        let (clock, engine, log) = setup(threePhases)
        engine.start()
        clock.advance(1000)
        engine.sync()

        engine.skip()

        let s = engine.snapshot()
        #expect(s.elapsedMs == 5000)
        #expect(s.phaseIndex == 1)
        #expect(log.phase == [0, 1])
    }

    @Test("skip ở pha cuối thì kết thúc buổi tập")
    func skipOnLastPhaseFinishes() {
        let (clock, engine, log) = setup(threePhases)
        engine.start()
        clock.advance(11_000) // đang ở pha cuối
        engine.sync()

        engine.skip()

        #expect(engine.snapshot().status == .done)
        #expect(log.done == 1)
    }

    @Test("skip xong vẫn chạy tiếp bình thường")
    func keepsRunningAfterSkip() {
        let (clock, engine, _) = setup(threePhases)
        engine.start()
        engine.skip()
        clock.advance(2000)
        engine.sync()
        #expect(engine.snapshot().elapsedMs == 7000)
        #expect(engine.snapshot().status == .running)
    }

    @Test("skip không có tác dụng khi chưa chạy")
    func skipDoesNothingWhenReady() {
        let (_, engine, _) = setup()
        engine.skip()
        #expect(engine.snapshot().status == .ready)
        #expect(engine.snapshot().elapsedMs == 0)
    }

    @Test("skip khi đang tạm dừng vẫn nhảy pha")
    func skipWorksWhilePaused() {
        let (clock, engine, _) = setup(threePhases)
        engine.start()
        clock.advance(1000)
        engine.sync()
        engine.pause()
        engine.skip()
        #expect(engine.snapshot().elapsedMs == 5000)
    }

    // MARK: - đặt lại / tập lại / xong

    @Test("reset đưa về mốc 0 và trạng thái sẵn sàng")
    func resetGoesBackToZero() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(3000)
        engine.sync()

        engine.reset()

        let s = engine.snapshot()
        #expect(s.status == .ready)
        #expect(s.elapsedMs == 0)
        #expect(s.phaseIndex == 0)
    }

    @Test("reset xong bấm chạy lại thì đếm từ đầu")
    func startAfterResetCountsFromZero() {
        let (clock, engine, _) = setup()
        engine.start()
        clock.advance(3000)
        engine.sync()
        engine.reset()
        engine.start()
        clock.advance(1000)
        engine.sync()
        #expect(engine.snapshot().elapsedMs == 1000)
    }

    @Test("restart chạy lại từ đầu và bíp pha mở màn")
    func restartAnnouncesFirstPhase() {
        let (clock, engine, log) = setup()
        engine.start()
        clock.advance(3000)
        engine.sync()
        log.phase.removeAll()

        engine.restart()

        #expect(engine.snapshot().status == .running)
        #expect(engine.snapshot().elapsedMs == 0)
        #expect(log.phase == [0])
    }

    @Test("chạy hết thì báo done đúng một lần")
    func doneFiresOnce() {
        let (clock, engine, log) = setup()
        engine.start()
        clock.advance(5000)
        engine.sync()

        #expect(log.done == 1)
        #expect(engine.snapshot().status == .done)

        clock.advance(10_000)
        engine.sync()
        engine.sync()
        #expect(log.done == 1, "sync sau khi xong không được báo lại")
    }

    // MARK: - snapshot

    @Test("snapshot mô tả đúng pha hiện tại và pha kế tiếp")
    func snapshotDescribesPhases() {
        let (clock, engine, _) = setup(threePhases)
        engine.start()
        clock.advance(2000)
        engine.sync()

        let s = engine.snapshot()
        #expect(s.phase?.kind == .work)
        #expect(s.nextPhase?.kind == .restSet)
        #expect(s.phaseRemainMs == 3000)
        #expect(s.phaseFraction == 0.6)
        #expect(s.totalRemainMs == 13_000)
        #expect(abs(s.totalFraction - 2.0 / 15.0) < 1e-9)
    }

    @Test("snapshot ở pha cuối có nextPhase = nil")
    func lastPhaseHasNoNext() {
        let (clock, engine, _) = setup(threePhases)
        engine.start()
        clock.advance(11_000)
        engine.sync()
        #expect(engine.snapshot().nextPhase == nil)
    }

    @Test("snapshot mang theo cài đặt đã dùng để dựng lịch")
    func snapshotCarriesConfig() {
        let (_, engine, _) = setup(threePhases)
        #expect(engine.snapshot().cfg?.work == 5)
        #expect(engine.snapshot().cfg?.sets == 2)
    }

    // MARK: - sự kiện

    @Test("huỷ đăng ký thì không nhận sự kiện nữa")
    func unsubscribeStopsEvents() {
        let clock = FakeClock()
        let engine = Engine(now: clock.now)
        var count = 0
        let sub = engine.subscribe { if case .change = $0 { count += 1 } }
        engine.load(onePhase)
        let afterLoad = count
        #expect(afterLoad > 0)

        sub.cancel()
        engine.start()
        clock.advance(1000)
        engine.sync()
        #expect(count == afterLoad)
    }

    @Test("load lại cài đặt mới thì dựng lại lịch")
    func reloadRebuildsSchedule() {
        let (_, engine, _) = setup(onePhase)
        #expect(engine.snapshot().totalMs == 5000)
        engine.load(threePhases)
        #expect(engine.snapshot().totalMs == 15_000)
        #expect(engine.snapshot().status == .ready)
    }

    @Test("getSchedule trả lịch đang dùng")
    func getScheduleReturnsCurrent() {
        let (_, engine, _) = setup(threePhases)
        let s = engine.getSchedule()
        #expect(s.phases.count == 3)
        #expect(s.totalMs == 15_000)
    }
}
