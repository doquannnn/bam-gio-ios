import Testing
@testable import BamGioCore

@Suite("Định dạng")
struct FormatTests {
    @Test("clamp giữ giá trị trong biên")
    func clampInBounds() {
        #expect(clamp(5, 1, 10) == 5)
        #expect(clamp(-3, 1, 10) == 1)
        #expect(clamp(99, 1, 10) == 10)
        #expect(clamp(1, 1, 1) == 1)
    }

    @Test("fmt: dưới 1 giờ ra \"m:ss\"")
    func underOneHour() {
        #expect(fmt(0) == "0:00")
        #expect(fmt(5) == "0:05")
        #expect(fmt(59) == "0:59")
        #expect(fmt(60) == "1:00")
        #expect(fmt(61) == "1:01")
        #expect(fmt(600) == "10:00")
        #expect(fmt(3599) == "59:59")
    }

    @Test("fmt: từ 1 giờ trở lên ra \"h:mm:ss\"")
    func overOneHour() {
        #expect(fmt(3600) == "1:00:00")
        #expect(fmt(3661) == "1:01:01")
        #expect(fmt(7325) == "2:02:05")
    }

    @Test("fmt: đầu vào rác không làm vỡ")
    func garbageInput() {
        #expect(fmt(-10) == "0:00")
        #expect(fmt(Double.nan) == "0:00")
        #expect(fmt(Double.infinity) == "0:00")
        // Giá trị hữu hạn nhưng khổng lồ: bên JS chỉ ra chuỗi vô nghĩa, còn
        // Swift sẽ CRASH nếu ép thẳng sang Int. Phải kẹp biên trước.
        #expect(fmt(1e30) != "")
    }

    @Test("fmt làm tròn về giây gần nhất")
    func roundsToNearest() {
        #expect(fmt(59.4) == "0:59")
        #expect(fmt(59.6) == "1:00")
    }

    @Test("fmtRemainMs làm tròn LÊN — còn 1ms vẫn phải hiện 1 giây")
    func remainRoundsUp() {
        #expect(fmtRemainMs(0) == "0:00")
        #expect(fmtRemainMs(1) == "0:01")
        #expect(fmtRemainMs(999) == "0:01")
        #expect(fmtRemainMs(1000) == "0:01")
        #expect(fmtRemainMs(1001) == "0:02")
        #expect(fmtRemainMs(-500) == "0:00")
    }

    @Test("fmtElapsedMs làm tròn XUỐNG — chạy 0.9s vẫn là 0 giây")
    func elapsedRoundsDown() {
        #expect(fmtElapsedMs(0) == "0:00")
        #expect(fmtElapsedMs(999) == "0:00")
        #expect(fmtElapsedMs(1000) == "0:01")
        #expect(fmtElapsedMs(1999) == "0:01")
        #expect(fmtElapsedMs(-5) == "0:00")
    }

    @Test("parseCount đọc số người dùng gõ, rác thì trả nil")
    func parsesUserInput() {
        #expect(parseCount("12") == 12)
        #expect(parseCount("007") == 7)
        #expect(parseCount("1a2") == 12)
        #expect(parseCount("") == nil)
        #expect(parseCount("abc") == nil)
        #expect(parseCount("  ") == nil)
    }
}
