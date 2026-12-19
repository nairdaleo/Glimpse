import XCTest
@testable import GlimpseCore

final class TopAppsTests: XCTestCase {
    func testHelpersCountTowardsTheOutermostApp() {
        XCTAssertEqual(TopAppsRanking.appPath(of: "/Applications/Browser.app/Contents/Frameworks/Browser Helper.app/Contents/MacOS/Browser Helper"), "/Applications/Browser.app")
        XCTAssertNil(TopAppsRanking.appPath(of: "/usr/bin/tool"))
        XCTAssertEqual(AppUsage(id: "/Applications/Browser.app", value: 1).name, "Browser")
        XCTAssertEqual(AppUsage(id: "/usr/bin/tool", value: 1).name, "tool")
    }

    func testRankingAddsUpSortsAndDropsIdleApps() {
        let ranked = TopAppsRanking.rank([("a", 1), ("b", 3), ("a", 4), ("idle", 0.01), ("bad", .nan)], minimum: 0.05)
        XCTAssertEqual(ranked, [AppUsage(id: "a", value: 5), AppUsage(id: "b", value: 3)])
        XCTAssertEqual(TopAppsRanking.rank((0..<40).map { ("\($0)", 1) }, minimum: 0).count, TopAppsRanking.limit)
    }

    func testTopAppsCardIsSavedAndLeavesMetricCardsAlone() throws {
        var card = PanelConfiguration(metric: .download, isCombinedNetwork: true)
        card.topApps = .power
        var settings = AppSettings()
        settings.panels = [card, PanelConfiguration(metric: .memory)]
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings.validated()))
        XCTAssertEqual(saved.panels.map(\.topApps), [.power, nil])
        XCTAssertFalse(saved.panels[0].isNetwork)
        XCTAssertTrue(saved.panels[0].requiredMetrics.isEmpty)
        XCTAssertEqual(saved.panelMetrics, [.memory])
    }
}
