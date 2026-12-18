import AppKit
import Combine
import UserNotifications
import GlimpseCore

/// Decides when the low battery alert fires and delivers the chosen kinds.
@MainActor
final class BatteryAlerter: NSObject, ObservableObject {
    /// True while the battery meter should glow.
    @Published private(set) var isGlowing = false
    /// True when macOS will not show Glimpse's notifications.
    @Published private(set) var notificationsDenied = false
    /// The level while the battery is low, for VoiceOver and the tooltip.
    private(set) var lowLevel: String?

    private var latch = BatteryAlertLatch()
    private var settings = BatteryAlertSettings()
    private var previewing = false
    private var previews = 0
    private var sound: NSSound?
    private static let identifier = "battery-low"
    /// The notification centre traps outside an app bundle (unit tests).
    private lazy var center: UNUserNotificationCenter? = {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        return center
    }()

    func update(_ reading: MetricReading?, settings: BatteryAlertSettings) {
        self.settings = settings
        let wasActive = latch.isActive
        let fires = latch.update(level: reading?.value, onBattery: reading?.onBattery, settings: settings)
        if !latch.isActive {
            lowLevel = nil
        } else if let value = reading?.value {
            lowLevel = MetricPresentation.formatted(value: value, metric: .battery)
        }
        refreshGlow()
        if fires, let lowLevel { deliver(level: lowLevel) }
        if wasActive && !latch.isActive { center?.removeDeliveredNotifications(withIdentifiers: [Self.identifier]) }
    }

    /// Plays the selected kinds now; the glow stays for a few seconds.
    func test(level: Double?, settings: BatteryAlertSettings) {
        self.settings = settings
        previewing = true
        previews += 1
        let preview = previews
        refreshGlow()
        deliver(level: MetricPresentation.formatted(value: level ?? Double(settings.threshold), metric: .battery))
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.previews == preview else { return }
            self.previewing = false
            self.refreshGlow()
        }
    }

    func requestPermission() {
        center?.requestAuthorization(options: [.alert]) { [weak self] _, _ in
            Task { @MainActor in self?.refreshPermission() }
        }
    }

    func refreshPermission() {
        center?.getNotificationSettings { [weak self] current in
            let denied = current.authorizationStatus == .denied
            Task { @MainActor in self?.notificationsDenied = denied }
        }
    }

    private func refreshGlow() {
        let glows = settings.glow && (latch.isActive || previewing)
        if isGlowing != glows { isGlowing = glows }
    }

    private func deliver(level: String) {
        if settings.sound {
            sound = NSSound(named: "Sosumi")
            sound?.play()
        }
        if settings.notification, let center {
            // Silent: the alert's own sound is a separate choice.
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Battery low")
            content.body = String(localized: "Your battery is at \(level). Connect to power soon.")
            center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
            refreshPermission()
        }
        if !settings.notification || notificationsDenied {
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
                .announcement: String(localized: "Battery low: \(level)"),
                .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
    }
}

extension BatteryAlerter: UNUserNotificationCenterDelegate {
    /// Without this, macOS hides the banner while Settings is the active window.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
