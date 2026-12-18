public struct BatteryAlertSettings: Codable, Equatable, Sendable {
    public static let thresholds = Array(stride(from: 5, through: 50, by: 5))
    /// Two pulses a second at most, below the three flashes a second that can trigger seizures.
    public static let pulseRange = 0.5...10.0
    public var isEnabled = false
    /// Battery percentage at or below which the alert fires.
    public var threshold = 20
    public var notification = true
    public var glow = true
    public var glowColour = MeterColour.custom(red: 1, green: 0.23, blue: 0.19)
    /// Seconds for one pulse of the glow; 0 keeps it steady.
    public var pulseSeconds = 2.0
    public var sound = false
    public init() {}

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = (try? values.decode(Bool.self, forKey: .isEnabled)) ?? isEnabled
        threshold = (try? values.decode(Int.self, forKey: .threshold)) ?? threshold
        notification = (try? values.decode(Bool.self, forKey: .notification)) ?? notification
        glow = (try? values.decode(Bool.self, forKey: .glow)) ?? glow
        glowColour = (try? values.decode(MeterColour.self, forKey: .glowColour)) ?? glowColour
        pulseSeconds = (try? values.decode(Double.self, forKey: .pulseSeconds)) ?? pulseSeconds
        sound = (try? values.decode(Bool.self, forKey: .sound)) ?? sound
    }

    func validated() -> BatteryAlertSettings {
        var result = self
        if !Self.thresholds.contains(threshold) { result.threshold = BatteryAlertSettings().threshold }
        if !pulseSeconds.isFinite {
            result.pulseSeconds = BatteryAlertSettings().pulseSeconds
        } else if pulseSeconds <= 0 {
            result.pulseSeconds = 0
        } else {
            result.pulseSeconds = min(Self.pulseRange.upperBound, max(Self.pulseRange.lowerBound, pulseSeconds))
        }
        return result
    }
}

extension AppSettings {
    /// The meters to draw while the battery bar glows, and which one is the battery.
    /// Without a battery meter one is shown for as long as the alert lasts, in the
    /// last place when all eight are taken.
    public func columnsShowingBattery(adding battery: ColumnConfiguration) -> (columns: [ColumnConfiguration], index: Int) {
        if let index = columns.firstIndex(where: { $0.metric == .battery }) { return (columns, index) }
        let shown = Array(columns.prefix(7)) + [battery]
        return (shown, shown.count - 1)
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
