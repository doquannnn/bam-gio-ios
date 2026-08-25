import Testing
@testable import BamGioCore

/// Chuỗi loại pha, cho dễ đọc khi so sánh.
private func kinds(_ s: Schedule) -> String {
    s.phases.map(\.kind.rawValue).joined(separator: ",")
}

@Suite("Lịch buổi tập")
struct ScheduleTests {
    @Test("Config trả mặc định khi không truyền gì")
    func defaultsWhenEmpty() {
        #expect(Config() == Config.defaults)
        #expect(Config.defaults.reps == 3)
        #expect(Config.defaults.sets == 4)
        #expect(Config.defaults.work == 30)
        #expect(Config.defaults.restSet == 15)
        #expect(Config.defaults.restRep == 60)
        #expect(Config.defaults.prep == 10)
    }

    @Test("Config kẹp giá trị ngoài biên")
    func clampsOutOfRange() {
        let c = Config(reps: 0, sets: 1000, work: -5, prep: 9999)
        #expect(c.reps == Config.Limits.reps.lowerBound)
        #expect(c.sets == Config.Limits.sets.upperBound)
        #expect(c.work == Config.Limits.work.lowerBound)
        #expect(c.prep == Config.Limits.prep.upperBound)
    }

    @Test("Config lấy mặc định cho khoá thiếu")
    func missingKeysFallBack() {
        let c = Config(reps: 5)
        #expect(c.reps == 5)
        #expect(c.sets == Config.defaults.sets)
        #expect(c.work == Config.defaults.work)
        #expect(c.restSet == Config.defaults.restSet)
    }

    @Test("sanitized() kẹp lại sau khi bị sửa trực tiếp")
    func sanitizeAfterMutation() {
        var c = Config()
        c.reps = 500
        c.work = 0
        let clean = c.sanitized()
        #expect(clean.reps == Config.Limits.reps.upperBound)
        #expect(clean.work == Config.Limits.work.lowerBound)
        #expect(c.reps == 500, "sanitized() không được sửa bản gốc")
    }

    @Test("build dựng đúng thứ tự pha lồng nhau")
    func nestedOrder() {
        let s = Schedule.build(
            Config(reps: 2, sets: 2, work: 10, restSet: 5, restRep: 20, prep: 3))
        #expect(kinds(s) == "prep,work,restSet,work,restRep,work,restSet,work")
    }

    @Test("build: prep = 0 thì không có pha chuẩn bị")
    func noPrep() {
        let s = Schedule.build(
            Config(reps: 1, sets: 1, work: 10, restSet: 5, restRep: 5, prep: 0))
        #expect(kinds(s) == "work")
    }

    @Test("build: sets = 1 thì không có nghỉ giữa hiệp")
    func noRestSetWhenSingleSet() {
        let s = Schedule.build(
            Config(reps: 2, sets: 1, work: 10, restSet: 30, restRep: 20, prep: 0))
        #expect(kinds(s) == "work,restRep,work")
    }

    @Test("build: reps = 1 thì không có nghỉ giữa rep")
    func noRestRepWhenSingleRep() {
        let s = Schedule.build(
            Config(reps: 1, sets: 2, work: 10, restSet: 5, restRep: 60, prep: 0))
        #expect(kinds(s) == "work,restSet,work")
    }

    @Test("build: thời gian nghỉ = 0 thì bỏ hẳn pha, không tạo pha rỗng")
    func zeroRestDropsPhase() {
        let s = Schedule.build(
            Config(reps: 2, sets: 2, work: 10, restSet: 0, restRep: 0, prep: 0))
        #expect(kinds(s) == "work,work,work,work")
        #expect(s.phases.allSatisfy { $0.durMs > 0 })
    }

    @Test("build: các pha nối liền nhau, không hở không chồng")
    func phasesAreContiguous() {
        let s = Schedule.build(
            Config(reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10))
        #expect(s.phases[0].startMs == 0)
        for i in 1..<s.phases.count {
            #expect(s.phases[i].startMs == s.phases[i - 1].endMs, "hở ở pha \(i)")
        }
        #expect(s.phases.last?.endMs == s.totalMs)
    }

    @Test("build: totalMs bằng tổng độ dài các pha")
    func totalIsSum() {
        let s = Schedule.build(.defaults)
        #expect(s.totalMs == s.phases.reduce(0) { $0 + $1.durMs })
    }

    @Test("build: tổng thời gian đúng với con số tính tay")
    func totalMatchesHandCalc() {
        // 10s chuẩn bị + 3 rep × (4 hiệp × 30s + 3 nghỉ hiệp × 15s) + 2 nghỉ rep × 60s
        //   = 10 + 3×165 + 120 = 625s
        let s = Schedule.build(
            Config(reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60, prep: 10))
        #expect(s.totalMs == 625_000)
    }

    @Test("build đánh số rep/hiệp đúng")
    func numbersRepsAndSets() {
        let s = Schedule.build(
            Config(reps: 2, sets: 3, work: 10, restSet: 5, restRep: 20, prep: 0))
        let work = s.phases.filter { $0.kind == .work }.map { "\($0.rep)-\($0.set)" }
        #expect(work == ["1-1", "1-2", "1-3", "2-1", "2-2", "2-3"])
    }

    @Test("build chuẩn hoá cài đặt rác trước khi dựng")
    func buildSanitizes() {
        var raw = Config()
        raw.reps = -1
        raw.sets = 0
        raw.work = 0
        let s = Schedule.build(raw)
        #expect(s.cfg?.reps == Config.Limits.reps.lowerBound)
        #expect(s.cfg?.sets == Config.Limits.sets.lowerBound)
        #expect(s.cfg?.work == Config.Limits.work.lowerBound)
        #expect(s.totalMs > 0)
    }

    @Test("phaseIndex(at:) tìm đúng pha, kể cả ngay tại mốc giao nhau")
    func findsPhaseAtBoundary() {
        let s = Schedule.build(
            Config(reps: 1, sets: 3, work: 10, restSet: 5, restRep: 0, prep: 4))
        // prep 0–4s | work 4–14 | rest 14–19 | work 19–29 | rest 29–34 | work 34–44
        #expect(s.phaseIndex(at: 0) == 0)
        #expect(s.phaseIndex(at: 3_999) == 0)
        #expect(s.phaseIndex(at: 4_000) == 1, "mốc giao thuộc về pha SAU")
        #expect(s.phaseIndex(at: 13_999) == 1)
        #expect(s.phaseIndex(at: 14_000) == 2)
        #expect(s.phaseIndex(at: 34_000) == 5)
    }

    @Test("phaseIndex(at:) kẹp biên hai đầu")
    func clampsBothEnds() {
        let s = Schedule.build(
            Config(reps: 1, sets: 1, work: 10, restSet: 0, restRep: 0, prep: 0))
        #expect(s.phaseIndex(at: -1000) == 0)
        #expect(s.phaseIndex(at: s.totalMs) == 0)
        #expect(s.phaseIndex(at: s.totalMs + 999_999) == 0)
    }

    @Test("phaseIndex(at:) trả -1 khi lịch rỗng")
    func emptyScheduleReturnsMinusOne() {
        #expect(Schedule.empty.phaseIndex(at: 0) == -1)
    }

    @Test("phaseIndex(at:) khớp với tìm tuyến tính trên lịch lớn")
    func matchesLinearSearch() {
        let s = Schedule.build(
            Config(reps: 20, sets: 8, work: 25, restSet: 12, restRep: 45, prep: 7))
        for t in [0, 1, 6_999, 7_000, 100_000, 500_123, s.totalMs - 1] {
            let linear = s.phases.firstIndex { t < $0.endMs } ?? -1
            #expect(s.phaseIndex(at: t) == linear, "lệch tại t=\(t)")
        }
    }

    @Test("totalSets = số rep × số hiệp")
    func totalSetsMultiplies() {
        #expect(Config(reps: 3, sets: 4).totalSets == 12)
        #expect(Config(reps: 1, sets: 1).totalSets == 1)
    }

    @Test("structureDescription viết tiếng Việt và bỏ vế không liên quan")
    func describesInVietnamese() {
        let full = Config(reps: 3, sets: 4, work: 30, restSet: 15, restRep: 60)
            .structureDescription
        #expect(full.contains("4 hiệp × 30s"))
        #expect(full.contains("nghỉ 15s giữa các hiệp"))
        #expect(full.contains("nghỉ 60s rồi sang rep tiếp theo"))

        let single = Config(reps: 1, sets: 1, work: 30, restSet: 15, restRep: 60)
            .structureDescription
        #expect(!single.contains("giữa các hiệp"))
        #expect(!single.contains("rep tiếp theo"))
    }
}
