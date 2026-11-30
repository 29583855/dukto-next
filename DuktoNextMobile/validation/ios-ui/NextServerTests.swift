import XCTest

// 日期：2026-11-26；独立Next验收工程只操作完整Qt产品，不启动测试版控制器。
final class MobileSendTests: XCTestCase {
    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func capture(_ app: XCUIApplication, _ name: String) {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = name
        screen.lifetime = .keepAlways
        add(screen)
        print("MOBILE_UI_TREE " + name + "\n" + app.debugDescription)
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func dismissKeyboardTeaching(_ app: XCUIApplication) {
        let teaching = app.staticTexts[
            "Speed up your typing by sliding your finger across the letters to compose a word."
        ]
        if teaching.waitForExistence(timeout: 60) {
            capture(app, "keyboard-teaching-preview")
            let proceed = app.buttons["Continue"]
            XCTAssertTrue(proceed.waitForExistence(timeout: 5))
            XCTAssertTrue(proceed.isHittable)
            proceed.tap()
            let closed = NSPredicate(format: "exists == false")
            expectation(for: closed, evaluatedWith: teaching)
            waitForExpectations(timeout: 10)
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
            capture(app, "keyboard-teaching-dismissed")
        }
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func tapKeyboard(_ app: XCUIApplication, _ text: String) throws {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        for character in text {
            let value = String(character)
            let identifier = value == " " ? "space" : value
            if !keyboard.keys[identifier].exists {
                if character.isLetter {
                    if keyboard.keys["letters"].exists {
                        keyboard.keys["letters"].tap()
                    }
                    if !keyboard.keys[identifier].exists {
                        let shift = keyboard.buttons["shift"]
                        XCTAssertTrue(shift.exists, "系统键盘缺少大小写切换键：" + value)
                        shift.tap()
                    }
                } else {
                    let numbers = keyboard.keys["numbers"]
                    XCTAssertTrue(numbers.exists, "系统键盘缺少数字布局切换键：" + value)
                    numbers.tap()
                }
            }
            let key = keyboard.keys[identifier]
            XCTAssertTrue(key.waitForExistence(timeout: 3), "系统键盘缺少实际按键：" + value)
            key.tap()
        }
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func documentCell(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        return app.collectionViews["File View"].cells
            .containing(.staticText, identifier: label).firstMatch
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func tapDocumentCell(_ app: XCUIApplication, _ label: String) {
        let cell = documentCell(app, label)
        XCTAssertTrue(cell.waitForExistence(timeout: 15), "系统文件界面缺少文件单元：" + label)
        XCTAssertTrue(cell.isHittable, "系统文件单元不可点击：" + label)
        cell.tap()
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func documentNavigation(_ app: XCUIApplication) -> XCUIElement {
        return app.navigationBars["FullDocumentManagerViewControllerNavigationBar"]
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func waitForDocumentPicker(_ app: XCUIApplication) {
        XCTAssertTrue(documentNavigation(app).waitForExistence(timeout: 60), "系统Files导航栏未出现")
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func tapSystemNavigationButton(_ app: XCUIApplication, _ button: XCUIElement) {
        XCTAssertTrue(button.exists)
        XCTAssertTrue(button.isEnabled)
        if button.isHittable {
            button.tap()
        } else {
            capture(app, "picker-navigation-hit-test")
            let frame = button.frame
            XCTAssertGreaterThan(frame.width, 0)
            XCTAssertGreaterThan(frame.height, 0)
            XCTAssertTrue(documentNavigation(app).frame.contains(frame))
            XCTAssertTrue(app.frame.contains(frame))
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func cancelSystemDocuments(_ app: XCUIApplication) {
        let navigation = documentNavigation(app)
        for level in 0..<6 {
            let cancel = navigation.buttons["Cancel"]
            let back = navigation.buttons.matching(NSPredicate(
                format: "label IN %@", ["On My iPhone", "Browse", "Back", "Dukto Next",
                                        "a-ios-io-source", "a-ios-io-export", "a-ios-directory-probe"]
            )).firstMatch
            let ready = NSPredicate { _, _ in cancel.exists || back.exists }
            expectation(for: ready, evaluatedWith: app)
            waitForExpectations(timeout: 30)
            capture(app, "picker-cancel-navigation-" + String(level))
            if cancel.exists {
                tapSystemNavigationButton(app, cancel)
                waitForDocumentPickerClosed(app)
                return
            }
            XCTAssertTrue(back.exists, "系统Files缺少可验证的返回或取消按钮")
            tapSystemNavigationButton(app, back)
        }
        XCTFail("系统Files返回六级后仍缺少取消入口")
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func waitForDocumentPickerClosed(_ app: XCUIApplication) {
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: documentNavigation(app))
        waitForExpectations(timeout: 30)
    }

    // 日期：2026-11-26；复用已验的真实系统控件操作，缺失或不可点击立即失败。
    @MainActor
    func openApplicationDocuments(_ app: XCUIApplication, _ required: String) {
        // 日期：2026-11-29；新安装后 Files 可停在空的最近项目，先切换系统标签再查找本机位置。
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        let recent = tabs.buttons["Recents"]
        if recent.exists && recent.isSelected {
            let browse = tabs.buttons["Browse"]
            XCTAssertTrue(browse.isHittable)
            browse.tap()
            expectation(for: NSPredicate { _, _ in browse.isSelected }, evaluatedWith: browse)
            waitForExpectations(timeout: 15)
        }
        for _ in 0..<5 {
            if documentCell(app, required).exists { return }
            let application = documentCell(app, "Dukto Next")
            if application.exists && application.isHittable {
                application.tap()
                continue
            }
            var navigated = false
            for label in ["a-ios-io-source", "Dukto Next", "On My iPhone", "Browse"] {
                let back = app.navigationBars.buttons[label].firstMatch
                if back.exists && back.isHittable {
                    back.tap()
                    navigated = true
                    break
                }
            }
            if navigated { continue }
            // 日期：2026-11-29；实测浏览页将本机位置暴露为侧栏单元，等待切页后按标识定位。
            let local = app.cells["DOC.sidebar.item.On My iPhone"]
            if local.waitForExistence(timeout: 15) && local.isHittable {
                local.tap()
                continue
            }
            capture(app, "storage-navigation-unavailable")
            XCTFail("系统Files无法导航到应用目录")
            return
        }
        XCTAssertTrue(documentCell(app, required).waitForExistence(timeout: 15))
    }

    // 日期：2026-11-26；从真实标签栏与屏幕尺寸确定正文区域，避免点击底部状态区后误判产品。
    @MainActor
    func serverSeek(_ app: XCUIApplication, _ element: XCUIElement, towardStart: Bool = false) {
        let tab = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "连接与文件")).firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        let top = tab.frame.maxY + 16
        let bottom = app.frame.maxY - 130
        XCTAssertGreaterThan(bottom - top, 120)
        for attempt in 0..<16 {
            var upward = !towardStart
            if element.exists && !element.frame.isEmpty {
                if element.isHittable && element.frame.minY >= top && element.frame.maxY <= bottom {
                    return
                }
                upward = element.frame.minY >= top
            }
            if attempt == 15 { break }
            // 日期：2026-11-30；正文列表会截获拖动，沿16点内容边距内的空白滚动外层。
            let x = app.frame.minX + 8
            let high = top + 40
            let low = bottom - 30
            let origin = app.coordinate(withNormalizedOffset: .zero).withOffset(
                CGVector(dx: x, dy: upward ? low : high))
            let target = app.coordinate(withNormalizedOffset: .zero).withOffset(
                CGVector(dx: x, dy: upward ? high : low))
            origin.press(forDuration: 0.05, thenDragTo: target)
        }
        capture(app, "next-control-unreachable")
        // 日期：2026-11-30；缺失元素只输出查询，避免读取label再次抛错遮蔽原始证据。
        XCTFail("服务器控件无法滚入正文安全区域：" + String(describing: element))
    }

    // 日期：2026-11-26；参数逐键从真实键盘输入，完成键退出键盘后才继续滚动。
    @MainActor
    func serverEnter(_ app: XCUIApplication, _ label: String, _ value: String,
                     replacingExisting: Bool = false) throws {
        let field = app.textFields[label]
        serverSeek(app, field)
        XCTAssertTrue(field.isHittable)
        field.tap()
        dismissKeyboardTeaching(app)
        if replacingExisting {
            // 日期：2026-11-30；点到文本末尾，再逐键删除原值，最后读取实际新地址。
            let previous = try XCTUnwrap(field.value as? String)
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            let delete = app.keyboards.firstMatch.descendants(matching: .any).matching(
                NSPredicate(format: "identifier ==[c] %@ OR label ==[c] %@", "delete", "delete")
            ).firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "系统键盘缺少删除键")
            for _ in previous { delete.tap() }
        }
        try tapKeyboard(app, value)
        XCTAssertEqual(field.value as? String, value)
        capture(app, "next-field-entered")
        let keyboard = app.keyboards.firstMatch
        let finish = keyboard.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@ OR identifier IN %@",
            ["Return", "return", "Done", "done", "Go", "go"],
            ["Return", "return", "Done", "done", "Go", "go"])).firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 5), "系统键盘缺少完成键")
        XCTAssertTrue(finish.isHittable)
        finish.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: keyboard)
        waitForExpectations(timeout: 10)
    }

    // 日期：2026-11-26；按已滚入正文的输入框及相邻按钮实际矩形选择，拒绝第一个同名按钮。
    @MainActor
    func serverChoose(_ app: XCUIApplication, _ label: String) {
        let field = app.textFields[label]
        serverSeek(app, field)
        let buttons = app.buttons.matching(NSPredicate(format: "label == %@", "选择")).allElementsBoundByIndex
        let candidates = buttons.filter {
            $0.isEnabled && $0.isHittable && $0.frame.minX >= field.frame.maxX - 1 &&
            abs($0.frame.midY - field.frame.midY) < 8
        }
        XCTAssertEqual(candidates.count, 1, "输入框没有唯一可操作的相邻选择按钮：" + label)
        guard let button = candidates.first else { return }
        button.tap()
    }

    // 日期：2026-11-26；只承认产品实际状态文字，超时保留界面；服务端与落盘还须独立核验。
    @MainActor
    func serverStatus(_ app: XCUIApplication, _ text: String) {
        let status = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 60), "未出现服务器状态：" + text)
        capture(app, "next-status")
    }

    // 日期：2026-11-29；先逐键填写公开地址和指纹，完成后才开始短时配对文件的有效期。
    @MainActor
    func testPreparePairingForm() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-pair-final") }
        let welcome = app.buttons["开始使用"]
        if welcome.waitForExistence(timeout: 5) { welcome.tap() }
        let open = app.buttons["服务器 · 上传 / 下载"]
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        XCTAssertTrue(open.isHittable)
        open.tap()
        let pairing = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "首次连接：展开配对设置")).firstMatch
        serverSeek(app, pairing)
        pairing.tap()
        try serverEnter(app, "服务器 IP:端口（默认 4646）", "__NEXT_TARGET__")
        try serverEnter(app, "核对服务器 SHA-256 指纹", "__NEXT_FINGERPRINT__")
    }

    // 日期：2026-11-29；通过实际 Files 导入刚颁发的凭据，配对后用已保存资料执行浏览。
    @MainActor
    func testNextPairAndBrowse() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-pair-browse-final") }
        let pairing = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "首次连接：展开配对设置")).firstMatch
        for attempt in 0..<2 {
            serverChoose(app, "配对文件路径")
            waitForDocumentPicker(app)
            capture(app, "next-pair-picker-" + String(attempt))
            if attempt == 0 { cancelSystemDocuments(app) }
        }
        openApplicationDocuments(app, "a-next-pairing.json")
        tapDocumentCell(app, "a-next-pairing.json")
        let confirm = app.buttons["Open"]
        if confirm.waitForExistence(timeout: 3) && confirm.isHittable { confirm.tap() }
        waitForDocumentPickerClosed(app)
        let submit = app.buttons["配对并保存资料"]
        serverSeek(app, submit)
        submit.tap()
        serverStatus(app, "配对成功；客户端 UUID：")
        serverSeek(app, pairing, towardStart: true)
        pairing.tap()
        let browse = app.buttons["浏览"]
        serverSeek(app, browse)
        browse.tap()
        serverStatus(app, "当前页 1 项")
    }

    // 日期：2026-11-26；应用目录选择后下载含中文、空文件与空目录的真实服务器目录。
    @MainActor
    func testNextDownload() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-download-final") }
        try serverEnter(app, "共享内相对路径；空表示共享根", "bundle")
        serverChoose(app, "本地保存目录（须已存在）")
        let confirm = app.buttons["OK"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        XCTAssertTrue(confirm.isHittable)
        confirm.tap()
        let download = app.buttons["下载"]
        serverSeek(app, download)
        XCTAssertTrue(download.isEnabled)
        download.tap()
        serverStatus(app, "任务状态：completed")
    }

    // 日期：2026-11-26；系统Files选择真实上传目录，保留双方结果由独立服务端逐条回读。
    @MainActor
    func testNextUploadDirectory() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-upload-final") }
        let upload = app.buttons["上传目录"]
        for attempt in 0..<2 {
            serverSeek(app, upload)
            upload.tap()
            waitForDocumentPicker(app)
            capture(app, "next-upload-picker-" + String(attempt))
            if attempt == 0 { cancelSystemDocuments(app) }
        }
        openApplicationDocuments(app, "a-next-upload")
        tapDocumentCell(app, "a-next-upload")
        let confirm = app.navigationBars.buttons.matching(
            NSPredicate(format: "label IN %@", ["Open", "Done"])).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.isEnabled && confirm.isHittable)
        confirm.tap()
        waitForDocumentPickerClosed(app)
        serverStatus(app, "任务状态：completed")
    }

    // 日期：2026-11-30；从列表选择资料，实际改到原身份服务的新端口并验证保存。
    @MainActor
    func testMigratePairedProfile() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-profiles-final") }
        let toggle = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "选择 / 管理已保存资料")).firstMatch
        serverSeek(app, toggle, towardStart: true)
        toggle.tap()
        serverStatus(app, "本页已保存资料 1 项")
        // 日期：2026-11-30；实际Qt资料行暴露为Other，子标签为StaticText，以容器角色精确选择。
        let row = app.otherElements.matching(NSPredicate(
            format: "label == %@", "default · 已配对\n__NEXT_TARGET__")).firstMatch
        serverSeek(app, row)
        row.tap()
        let target = app.textFields["新服务器 IP:端口"]
        serverSeek(app, target)
        XCTAssertEqual(target.value as? String, "__NEXT_TARGET__")
        try serverEnter(app, "新服务器 IP:端口", "__NEXT_MIGRATION_TARGET__", replacingExisting: true)
        let save = app.buttons["验证新地址并保存"]
        serverSeek(app, save)
        save.tap()
        serverStatus(app, "新地址通过原服务身份认证")
        XCTAssertEqual(target.value as? String, "__NEXT_MIGRATION_TARGET__")
    }

    // 日期：2026-11-30；取消真实删除对话框，独立宿主在本步骤后核对资料字节与授权。
    @MainActor
    func testCancelProfileDeletion() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-profile-cancel-final") }
        let remove = app.buttons["删除本机资料…"]
        serverSeek(app, remove)
        remove.tap()
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10) && cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(remove.isEnabled)
    }

    // 日期：2026-11-30；确认真实删除对话框并刷新列表，宿主核对文件消失及下载保留。
    @MainActor
    func testDeletePairedProfile() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "org.duktonext.mobile")
        app.activate()
        defer { capture(app, "next-profile-delete-final") }
        let remove = app.buttons["删除本机资料…"]
        serverSeek(app, remove)
        remove.tap()
        let confirm = app.buttons["OK"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10) && confirm.isHittable)
        confirm.tap()
        serverStatus(app, "已删除本机资料")
        // 日期：2026-11-30；Qt iOS禁用按钮仍报告isEnabled，改验编辑清空和真实触摸无删除入口。
        let unselected = app.staticTexts["请选择一份资料后修改或删除"]
        XCTAssertTrue(unselected.waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["新服务器 IP:端口"].value as? String, "")
        XCTAssertEqual(app.textFields["证书中的服务器名（原资料默认值）"].value as? String, "")
        remove.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(confirm.waitForExistence(timeout: 3), "未选择资料时仍可重新打开删除确认框")
        XCTAssertFalse(app.buttons["Cancel"].exists)
        capture(app, "next-profile-deleted-unselected")
        let refresh = app.buttons["刷新首页"]
        serverSeek(app, refresh, towardStart: true)
        refresh.tap()
        serverStatus(app, "本页已保存资料 0 项")
    }

}
