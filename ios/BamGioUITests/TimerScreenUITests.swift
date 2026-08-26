import XCTest

/// Bấm nút thật trên simulator và kiểm màn hình phản ứng đúng.
///
/// Bộ test trong `BamGioCore` đã canh phần logic. Chỗ này canh phần mà biên
/// dịch sạch KHÔNG bao giờ bắt được: nút có bấm được không, nhãn có đổi không,
/// tạm dừng thì số có đứng lại không.
final class TimerScreenUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        return app
    }

    private func phase(_ app: XCUIApplication) -> String {
        app.staticTexts["phaseLabel"].label
    }

    /// Lưu ảnh màn hình vào tmp của runner. Thư mục này nằm trong data container
    /// của simulator nên đọc lại được từ máy thật.
    private func save(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("bamgio-\(name).png")
        try? png.write(to: url)
    }

    func testTrangThaiSanSang() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["phaseLabel"].waitForExistence(timeout: 5))
        XCTAssertEqual(phase(app), "CHUẨN BỊ")
        XCTAssertEqual(app.staticTexts["bigNumber"].label, "0:10")
        XCTAssertEqual(app.staticTexts["repSet"].label, "Rep 1/3 · Hiệp 1/4")
        XCTAssertEqual(app.buttons["primaryButton"].label, "Bắt đầu")

        // Chưa chạy thì hai nút phụ phải mờ.
        XCTAssertFalse(app.buttons["skipButton"].isEnabled)
        XCTAssertFalse(app.buttons["resetButton"].isEnabled)
    }

    func testBatDauThiDongHoChay() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["bigNumber"].waitForExistence(timeout: 5))
        app.buttons["primaryButton"].tap()

        XCTAssertEqual(app.buttons["primaryButton"].label, "Tạm dừng")
        XCTAssertTrue(app.buttons["skipButton"].isEnabled)

        let before = app.staticTexts["bigNumber"].label
        Thread.sleep(forTimeInterval: 2.2)
        let after = app.staticTexts["bigNumber"].label
        XCTAssertNotEqual(before, after, "số phải đếm xuống")
    }

    func testTamDungThiSoDungLai() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["bigNumber"].waitForExistence(timeout: 5))
        app.buttons["primaryButton"].tap()
        Thread.sleep(forTimeInterval: 1.2)

        app.buttons["primaryButton"].tap() // tạm dừng
        XCTAssertEqual(app.buttons["primaryButton"].label, "Tiếp tục")

        let frozen = app.staticTexts["bigNumber"].label
        Thread.sleep(forTimeInterval: 2.2)
        XCTAssertEqual(app.staticTexts["bigNumber"].label, frozen, "tạm dừng thì số phải đứng")

        app.buttons["primaryButton"].tap() // chạy tiếp
        XCTAssertEqual(app.buttons["primaryButton"].label, "Tạm dừng")
    }

    func testBoQuaChuyenSangPhaKeTiep() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["bigNumber"].waitForExistence(timeout: 5))
        app.buttons["primaryButton"].tap()
        XCTAssertEqual(phase(app), "CHUẨN BỊ")

        app.buttons["skipButton"].tap()
        XCTAssertEqual(phase(app), "TẬP")
        XCTAssertEqual(app.staticTexts["bigNumber"].label, "0:30")
        XCTAssertEqual(app.staticTexts["repSet"].label, "Rep 1/3 · Hiệp 1/4")
        save("tap")

        app.buttons["skipButton"].tap()
        XCTAssertEqual(phase(app), "NGHỈ")
        save("nghi")
        XCTAssertEqual(app.staticTexts["bigNumber"].label, "0:15")
        // Pha nghỉ phải đếm theo hiệp SẮP tới, không phải hiệp vừa xong.
        XCTAssertEqual(app.staticTexts["repSet"].label, "Rep 1/3 · Hiệp 2/4")
        XCTAssertEqual(app.staticTexts["nextPhase"].label, "Tiếp theo: Tập · Rep 1 · Hiệp 2")
    }

    func testBoQuaHetBuoiThiRaManHinhHoanThanh() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["bigNumber"].waitForExistence(timeout: 5))
        app.buttons["primaryButton"].tap()

        // Lịch mặc định có 24 pha; bỏ qua tối đa 40 lần cho dư.
        let skip = app.buttons["skipButton"]
        var taps = 0
        while skip.isEnabled && taps < 40 {
            skip.tap()
            taps += 1
        }

        save("hoanthanh")
        XCTAssertEqual(phase(app), "HOÀN THÀNH")
        XCTAssertTrue(app.images["doneIcon"].exists, "phải hiện cái cúp")
        XCTAssertEqual(app.buttons["primaryButton"].label, "Tập lại")
        // 24 pha ⇒ 23 lần nhảy để tới pha cuối, cộng 1 lần nữa mới kết thúc.
        XCTAssertEqual(taps, 24, "lịch mặc định có 24 pha nên phải bỏ qua đúng 24 lần")
    }

    func testDatLaiDuaVeMocDau() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["bigNumber"].waitForExistence(timeout: 5))
        app.buttons["primaryButton"].tap()
        app.buttons["skipButton"].tap()
        XCTAssertEqual(phase(app), "TẬP")

        app.buttons["resetButton"].tap()

        XCTAssertEqual(phase(app), "CHUẨN BỊ")
        XCTAssertEqual(app.staticTexts["bigNumber"].label, "0:10")
        XCTAssertEqual(app.buttons["primaryButton"].label, "Bắt đầu")
    }
}
