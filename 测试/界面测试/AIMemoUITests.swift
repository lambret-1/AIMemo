import XCTest

final class AIMemoUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTabNavigationShowsCoreDestinations() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 20), "启动后应出现底部 Tab 栏")
        XCTAssertTrue(tabBar.buttons["备忘录"].exists, "应存在备忘录 Tab")
        XCTAssertTrue(tabBar.buttons["搜索"].exists, "应存在搜索 Tab")
        XCTAssertTrue(tabBar.buttons["设置"].exists, "应存在设置 Tab")

        tabBar.buttons["搜索"].tap()
        XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 8), "应进入搜索页")
        XCTAssertTrue(app.staticTexts["搜索备忘录"].waitForExistence(timeout: 5), "空查询应显示搜索引导")

        tabBar.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 8), "应进入设置页")
        XCTAssertTrue(app.staticTexts["同步"].waitForExistence(timeout: 5), "设置页应展示同步分区")

        tabBar.buttons["备忘录"].tap()
        XCTAssertTrue(app.navigationBars["备忘录"].waitForExistence(timeout: 8), "应返回备忘录列表")
    }
}