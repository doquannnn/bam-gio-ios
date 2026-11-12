import XCTest

/// Chạy trên iPhone thật (không dùng Simulator). App được mở với `-uiTesting`
/// `-uiTestReset`: dùng kho cài đặt riêng của test (không đụng cài đặt/phiên thật) và
/// xoá kho đó trước mỗi test, không ghi buổi tập vào Sức khoẻ và
/// hiện các phần tử trợ năng ẩn `debug.*` để đọc kết quả mà UI không hiển thị.
final class BamGioUITests: XCTestCase {
    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-uiTestReset"]
        app.launch()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10), "Settings screen did not appear")
    }

    override func tearDownWithError() throws {
        guard let app else { return }
        if app.state != .runningForeground { app.activate() }
        endWorkoutIfNeeded()
    }

    // MARK: - Ô nhập số

    /// Gõ số rồi bấm Start ngay khi bàn phím còn mở: giá trị vừa gõ phải được dùng.
    func testTypedValuesApplyWhenStartingImmediately() throws {
        setField("Sets per rep", "2")
        setField("Work per set", "20")
        setField("Get ready", "0")
        // Gõ ô Reps cuối cùng và không bấm Done: đây là giá trị dễ bị bỏ qua nhất.
        setField("Reps", "3")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard should still be open")
        app.buttons["Start"].tap()

        XCTAssertTrue(app.staticTexts["Rep 1/3 · Set 1/2"].waitForExistence(timeout: 8),
                      "Workout did not start with the typed Reps/Sets values")
        XCTAssertTrue(app.staticTexts["Work"].exists, "Get ready = 0 should start directly in Work")
        attachScreenshot("typed-values-started")
    }

    // MARK: - Ảnh duyệt giao diện

    /// Chụp các màn chính để duyệt design trên iPhone thật: Cài đặt, Đang tập, Tạm dừng.
    func testDesignScreenshots() throws {
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        attachScreenshot("design-settings")
        let toggle = app.switches["Save workouts to Health"]
        scrollTo(toggle)
        attachScreenshot("design-settings-device")

        setField("Get ready", "5")
        dismissKeyboard()
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 8))
        sleep(2)
        attachScreenshot("design-workout-prep")
        sleep(5)
        attachScreenshot("design-workout-work")
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        attachScreenshot("design-workout-paused")
    }

    // MARK: - Giữ sáng màn hình

    func testKeepScreenOnFollowsWorkoutState() throws {
        setField("Work per set", "120")
        dismissKeyboard()
        XCTAssertEqual(probe("debug.idleTimer"), "off", "Idle timer must be normal on Settings")

        app.buttons["Start"].tap()
        XCTAssertTrue(waitForProbe("debug.idleTimer", "on"), "Running workout should keep screen on")

        app.buttons["Pause"].tap()
        XCTAssertTrue(waitForProbe("debug.idleTimer", "off"), "Paused workout should allow auto-lock")

        app.buttons["Resume"].tap()
        XCTAssertTrue(waitForProbe("debug.idleTimer", "on"), "Resumed workout should keep screen on again")

        endWorkoutIfNeeded()
        XCTAssertTrue(waitForProbe("debug.idleTimer", "off"), "Ending the workout should restore auto-lock")

        let toggle = app.switches["Keep screen on during workouts"]
        scrollTo(toggle)
        XCTAssertEqual(toggle.value as? String, "1", "Keep screen on defaults to on")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 8))
        XCTAssertTrue(waitForProbe("debug.idleTimer", "off"), "Toggle off: running workout must not block auto-lock")
    }

    // MARK: - Lưu vào Sức khoẻ

    /// Công tắc mặc định bật và giữ lựa chọn sau khi mở lại app (không `-uiTestReset`).
    /// Bản `-uiTesting` không ghi Sức khoẻ, nên kiểm tra việc ghi thật bằng tay.
    func testSaveToHealthTogglePersists() throws {
        let toggle = app.switches["Save workouts to Health"]
        scrollTo(toggle)
        XCTAssertEqual(toggle.value as? String, "1", "Save to Health defaults to on")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")

        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        scrollTo(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "Save to Health choice must survive relaunch")
        attachScreenshot("save-to-health-off")
    }

    // MARK: - Chạy nền

    /// Khoảng 3 phút ở Home, tắt tiếng tích (trường hợp trước đây dễ đứng nhất).
    /// Island phải được app cập nhật ở mỗi lần đổi pha.
    func testIslandKeepsAdvancingForThreeMinutesAtHome() throws {
        app.buttons["Mute countdown ticks"].tap()
        // 5 + 3 × (3×15 + 2×5) + 2×10 = 190 giây, 18 pha.
        configure(reps: 3, sets: 3, work: 15, restSet: 5, restRep: 10, prep: 5)
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 8))
        sleep(2)

        XCUIDevice.shared.press(.home)
        let labels = observeIsland(for: 195, every: 10)
        print("ISLAND LABELS (home, muted): \(labels)")

        app.activate()
        XCTAssertTrue(app.staticTexts["Done!"].waitForExistence(timeout: 10), "Workout should have finished")
        let publishes = Int(probe("debug.bgPublishes")) ?? 0
        print("BACKGROUND PUBLISHES (home, muted): \(publishes)")
        add(XCTAttachment(string: "publishes=\(publishes)\n" + labels.joined(separator: "\n")))
        // 17 lần đổi pha, ít nhất 15 diễn ra khi app ở nền.
        XCTAssertGreaterThanOrEqual(publishes, 13,
            "App was suspended in the background: only \(publishes) Live Activity updates were sent")
        XCTAssertFalse(labels.contains { $0.contains("Open app") }, "Island went stale: \(labels)")
    }

    /// Siri chiếm âm thanh giống cuộc gọi: sau đó audio và Island phải tự chạy tiếp.
    func testIslandRecoversAfterSiriInterruption() throws {
        // Pha ngắn để có nhiều lần đổi pha trong cửa sổ quan sát; tiếng tích bật (mặc định).
        // 5 + 2 × (4×10 + 3×5) + 5 = 120 giây.
        configure(reps: 2, sets: 4, work: 10, restSet: 5, restRep: 5, prep: 5)
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 8))
        let started = Date()

        XCUIDevice.shared.press(.home)
        sleep(4)
        // iOS 27: Siri bật và trả lời bình thường nhưng XCTest không nhận ra giao diện
        // Siri mới. Đúng 60 giây sau lệnh gọi, XCTest báo "Timed out waiting for Siri
        // to activate" và cắt ngang thân test (kể cả khi gọi trên luồng khác). Vì vậy
        // gọi Siri trên luồng nền và làm xong mọi kiểm tra trong vòng ~50 giây.
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        options.issueMatcher = { $0.compactDescription.contains("Siri") }
        XCTExpectFailure("XCTest on iOS 27 does not detect the new Siri UI", options: options)
        continueAfterFailure = true
        let siri = XCUIDevice.shared.siriService
        let activate = NSSelectorFromString("activateWithVoiceRecognitionText:")
        let siriCalled = Date()
        Thread.detachNewThread { _ = siri.perform(activate, with: "What time is it") }
        sleep(9)
        attachScreenshot("siri")
        XCUIDevice.shared.press(.home)
        let labels = observeIsland(for: 30, every: 6)
        add(XCTAttachment(string: labels.joined(separator: "\n")))

        app.activate()
        let publishes = Int(probe("debug.bgPublishes")) ?? 0
        let restarts = Int(probe("debug.audioRestarts")) ?? 0
        let elapsed = Date().timeIntervalSince(started)
        add(XCTAttachment(string: "publishes=\(publishes) restarts=\(restarts) elapsed=\(Int(elapsed))s "
            + "checkedAfterSiri=\(Int(Date().timeIntervalSince(siriCalled)))s"))
        XCTAssertLessThan(Date().timeIntervalSince(siriCalled), 58, "Checks must finish before XCTest's Siri timeout")
        // Lịch: pha đổi ở giây 5, 15, 20, 30, 35, 45, 50. Đến lúc kiểm tra (~50 giây
        // sau Start) đã có ≥ 6 lần đổi pha, đều diễn ra khi app ở nền.
        let expected = [5.0, 15, 20, 30, 35, 45, 50, 60].filter { $0 < elapsed - 3 }.count
        XCTAssertGreaterThanOrEqual(publishes, expected - 1,
            "Live Activity stopped updating around Siri: \(publishes) background updates, expected ~\(expected)")
        let seen = labels.filter { $0 != "(none)" }
        XCTAssertFalse(seen.contains { $0.contains("Open app") }, "Island went stale after Siri: \(labels)")
        XCTAssertGreaterThanOrEqual(Set(seen).count, 2, "Island did not advance after Siri: \(labels)")
    }

    // MARK: - Helpers

    private func configure(reps: Int, sets: Int, work: Int, restSet: Int, restRep: Int, prep: Int) {
        setField("Reps", "\(reps)")
        setField("Sets per rep", "\(sets)")
        setField("Work per set", "\(work)")
        setField("Rest between sets", "\(restSet)")
        setField("Rest between reps", "\(restRep)")
        setField("Get ready", "\(prep)")
        dismissKeyboard()
    }

    private func setField(_ title: String, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        // Đóng bàn phím của ô trước: bàn phím đẩy thanh Start lên giữa màn hình và
        // làm bố cục dịch chuyển, chạm theo toạ độ cũ có thể rơi vào nút Start.
        dismissKeyboard()
        let field = app.textFields[title]
        scrollTo(field)
        guard isReachable(field) else {
            XCTFail("\(title) is not visible above the Start bar", file: file, line: line)
            return
        }
        // Chạm mép phải để con trỏ nằm cuối số cũ.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        guard XCTWaiter.wait(for: [expectation(for: focused, evaluatedWith: field)], timeout: 3) == .completed else {
            XCTFail("\(title) did not get keyboard focus", file: file, line: line)
            return
        }
        let count = ((field.value as? String) ?? "").count + 1
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count))
        field.typeText(value)
        XCTAssertEqual(field.value as? String, value, "Could not type into \(title)", file: file, line: line)
    }

    private func dismissKeyboard() {
        guard app.keyboards.firstMatch.exists else { return }
        let done = app.toolbars.buttons["Done"].exists ? app.toolbars.buttons["Done"] : app.buttons["Done"]
        if done.exists { done.tap() }
        let gone = NSPredicate(format: "exists == false")
        _ = XCTWaiter.wait(for: [expectation(for: gone, evaluatedWith: app.keyboards.firstMatch)], timeout: 3)
    }

    /// Thanh Start (và bàn phím) nằm đè lên đáy ScrollView: phần tử "hittable" theo
    /// khung vẫn có thể bị che, nên chỉ coi là dùng được khi nằm hẳn phía trên nút Start.
    private func isReachable(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let start = app.buttons["Start"]
        let bottom = start.exists ? start.frame.minY - 12 : app.frame.maxY
        return element.frame.maxY < bottom && element.frame.minY > 70
    }

    private func scrollTo(_ element: XCUIElement) {
        var attempts = 0
        while !isReachable(element) && attempts < 10 {
            let below = !element.exists || element.frame.minY > app.frame.midY
            if below { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
            attempts += 1
        }
    }

    private func probe(_ id: String) -> String {
        let element = app.descendants(matching: .any)[id]
        guard element.waitForExistence(timeout: 5) else { return "missing" }
        return element.label
    }

    private func waitForProbe(_ id: String, _ value: String, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if probe(id) == value { return true }
            usleep(300_000)
        }
        return false
    }

    /// Đọc nhãn trợ năng của Live Activity trên SpringBoard (Island compact) theo chu kỳ.
    private func observeIsland(for seconds: Int, every interval: Int) -> [String] {
        var labels: [String] = []
        var elapsed = 0
        while elapsed < seconds {
            let matches = springboard.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'Rep ' OR label CONTAINS 'Open app'"))
                .allElementsBoundByIndex.map(\.label)
            labels.append(matches.first ?? "(none)")
            if elapsed % 30 == 0 { attachScreenshot("home-\(elapsed)s") }
            sleep(UInt32(interval))
            elapsed += interval
        }
        return labels
    }

    private func endWorkoutIfNeeded() {
        if app.buttons["End"].exists {
            app.buttons["End"].tap()
            // Bản `-uiTesting` không lưu Sức khoẻ nên chỉ có nút "End Workout", không hỏi lưu.
            let confirm = app.buttons["End Workout"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 3), "End confirmation did not appear")
            XCTAssertFalse(app.buttons["End and Save to Health"].exists, "Save choice shown while saving is off")
            confirm.tap()
        } else if app.buttons["Settings"].exists {
            app.buttons["Settings"].tap()
        }
        _ = app.buttons["Start"].waitForExistence(timeout: 8)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
