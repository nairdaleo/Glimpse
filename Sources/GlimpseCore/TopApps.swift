import Foundation

/// What the Top apps card ranks by.
public enum TopAppsKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case cpu, network, power
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .cpu: return MetricID.cpu.title
        case .network: return String(localized: "Network")
        case .power: return String(localized: "Power")
        }
    }
}

/// One app, its helper processes included.
public struct AppUsage: Equatable, Identifiable, Sendable {
    /// Path of the app bundle, or of the executable when it isn't part of an app.
    public var id: String
    /// CPU: percent of the whole Mac. Network: bytes per second both ways. Power: only comparable within one list.
    public var value: Double
    public init(id: String, value: Double) {
        self.id = id
        self.value = value
    }
    public var name: String {
        let last = (id as NSString).lastPathComponent
        return last.hasSuffix(".app") ? String(last.dropLast(4)) : last
    }
}

public enum TopAppsReading: Equatable, Sendable {
    case apps([AppUsage])
    case unavailable
}

public enum TopAppsRanking {
    public static let limit = 12

    /// The outermost app bundle holding this executable, so "Chrome Helper.app" inside Chrome is Chrome.
    public static func appPath(of executable: String) -> String? {
        executable.range(of: ".app/").map { String(executable[..<$0.lowerBound]) + ".app" }
    }

    public static func rank(_ usage: [(id: String, value: Double)], minimum: Double) -> [AppUsage] {
        let totals = Dictionary(usage.map { ($0.id, $0.value) }, uniquingKeysWith: +)
        return Array(totals.filter { $0.value.isFinite && $0.value >= minimum }.map { AppUsage(id: $0.key, value: $0.value) }
            .sorted { $0.value == $1.value ? $0.id < $1.id : $0.value > $1.value }.prefix(limit))
    }
}
