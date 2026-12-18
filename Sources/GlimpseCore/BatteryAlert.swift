public struct BatteryAlertSettings: Codable, Equatable, Sendable {
    public static let thresholds = Array(stride(from: 5, through: 50, by: 5))
    public var isEnabled = false
    /// Battery percentage at or below which the alert fires.
    public var threshold = 20
    public var notification = true
    public var glow = true
    public var sound = false
    public init() {}

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = (try? values.decode(Bool.self, forKey: .isEnabled)) ?? isEnabled
        threshold = (try? values.decode(Int.self, forKey: .threshold)) ?? threshold
        notification = (try? values.decode(Bool.self, forKey: .notification)) ?? notification
        glow = (try? values.decode(Bool.self, forKey: .glow)) ?? glow
        sound = (try? values.decode(Bool.self, forKey: .sound)) ?? sound
    }

    func validated() -> BatteryAlertSettings {
        var result = self
        if !Self.thresholds.contains(threshold) { result.threshold = BatteryAlertSettings().threshold }
        return result
    }
}

/// Fires once per dip on battery power and re-arms only after the charge has
/// risen a few points above the threshold, so hovering around it stays quiet.
public struct BatteryAlertLatch: Sendable {
    public static let margin = 3.0
    private var hasFired = false
    /// True while the battery is low and the Mac is running from it.
    public private(set) var isActive = false
    public init() {}

    /// Returns true when the alert should be delivered now.
    public mutating func update(level: Double?, onBattery: Bool?, settings: BatteryAlertSettings) -> Bool {
        guard settings.isEnabled else { self = BatteryAlertLatch(); return false }
        guard let level, level.isFinite, let onBattery else { return false }
        let threshold = Double(settings.threshold)
        if level >= threshold + Self.margin { hasFired = false }
        let fires = onBattery && level <= threshold && !hasFired
        if fires { hasFired = true }
        isActive = hasFired && onBattery
        return fires
    }
}
