import XCTest
@testable import GlimpseCore

final class BatteryAlertTests: XCTestCase {
    private var enabled: BatteryAlertSettings {
        var settings = BatteryAlertSettings()
        settings.isEnabled = true
        return settings
    }

    func testFiresOnceAndRearmsAboveTheMargin() {
        var latch = BatteryAlertLatch()
        let fired = [21.0, 20, 19, 21, 22, 20, 23, 20].map { latch.update(level: $0, onBattery: true, settings: enabled) }
        XCTAssertEqual(fired, [false, true, false, false, false, false, false, true])
    }

    func testPluggingInClearsTheGlowWithoutRepeatingTheAlert() {
        var latch = BatteryAlertLatch()
        XCTAssertFalse(latch.update(level: 15, onBattery: false, settings: enabled))
        XCTAssertFalse(latch.isActive)
        XCTAssertTrue(latch.update(level: 15, onBattery: true, settings: enabled))
        XCTAssertTrue(latch.isActive)
        XCTAssertFalse(latch.update(level: 15, onBattery: false, settings: enabled))
        XCTAssertFalse(latch.isActive)
        XCTAssertFalse(latch.update(level: 15, onBattery: true, settings: enabled))
        XCTAssertTrue(latch.isActive)
    }

    func testMissingReadingChangesNothing() {
        var latch = BatteryAlertLatch()
        XCTAssertFalse(latch.update(level: nil, onBattery: nil, settings: enabled))
        XCTAssertTrue(latch.update(level: 10, onBattery: true, settings: enabled))
        XCTAssertFalse(latch.update(level: nil, onBattery: nil, settings: enabled))
        XCTAssertTrue(latch.isActive)
        XCTAssertFalse(latch.update(level: 10, onBattery: true, settings: enabled))
    }

    func testThresholdEditsAndDisabling() {
        var latch = BatteryAlertLatch()
        var settings = enabled
        XCTAssertFalse(latch.update(level: 25, onBattery: true, settings: settings))
        settings.threshold = 30
        XCTAssertTrue(latch.update(level: 25, onBattery: true, settings: settings))
        settings.threshold = 40
        XCTAssertFalse(latch.update(level: 25, onBattery: true, settings: settings))
        settings.threshold = 20
        XCTAssertFalse(latch.update(level: 25, onBattery: true, settings: settings))
        XCTAssertFalse(latch.isActive)
        XCTAssertFalse(latch.update(level: 5, onBattery: true, settings: BatteryAlertSettings()))
        XCTAssertFalse(latch.isActive)
    }

    func testOldAndInvalidDocumentsStayUsable() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(old.batteryAlert, BatteryAlertSettings())
        XCTAssertFalse(old.batteryAlert.isEnabled)
        let odd = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"batteryAlert":{"isEnabled":true,"threshold":900}}"#.utf8))
        XCTAssertTrue(odd.batteryAlert.isEnabled)
        XCTAssertEqual(odd.batteryAlert.threshold, 20)
        var settings = AppSettings()
        settings.batteryAlert.threshold = 35
        settings.batteryAlert.sound = true
        let copy = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(copy.batteryAlert, settings.batteryAlert)
    }

    func testGlowUsesTheBatteryMeterOrAddsOne() {
        let battery = ColumnConfiguration(metric: .battery, colour: .orange)
        var settings = AppSettings.initial
        XCTAssertEqual(settings.columnsShowingBattery(adding: battery).index, 3)
        XCTAssertEqual(settings.columnsShowingBattery(adding: battery).columns, settings.columns)
        settings = AppSettings()
        XCTAssertEqual(settings.columnsShowingBattery(adding: battery).columns, settings.columns + [battery])
        settings.columns = (0..<8).map { _ in ColumnConfiguration(metric: .cpu, colour: .mint) }
        let full = settings.columnsShowingBattery(adding: battery)
        XCTAssertEqual(full.columns.count, 8)
        XCTAssertEqual(full.columns[full.index], battery)
    }

    func testPulseSpeedStaysWithinSafeLimits() {
        func saved(_ seconds: Double) -> Double {
            var settings = AppSettings()
            settings.batteryAlert.pulseSeconds = seconds
            return settings.validated().batteryAlert.pulseSeconds
        }
        XCTAssertEqual([0, -1, 0.01, 0.5, 1.2, 10, 99, .nan].map(saved), [0, 0, 0.5, 0.5, 1.2, 10, 10, 2])
    }
}
