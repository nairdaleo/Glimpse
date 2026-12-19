import AppKit
import SwiftUI
import GlimpseCore

extension TopAppsKind {
    var symbol: String {
        switch self {
        case .cpu: return "cpu"
        case .network: return "network"
        case .power: return "bolt.fill"
        }
    }
}

/// The Top apps card: as many apps as fit, and a switch for what they are ranked by.
struct TopAppsContent: View {
    let kind: TopAppsKind
    let reading: TopAppsReading?
    let settings: AppSettings
    let colour: Color
    /// Nil in the settings preview, where clicks select and drag the card.
    let select: ((TopAppsKind) -> Void)?

    private static let rowHeight: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text("Top apps").font(.system(size: 11, weight: .medium)).foregroundColor(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                ForEach(TopAppsKind.allCases) { option in
                    if let select {
                        Button { select(option) } label: { symbol(option) }.buttonStyle(.plain)
                            .help(option.title)
                            .accessibilityLabel(option.title)
                            .accessibilityAddTraits(option == kind ? .isSelected : [])
                    } else { symbol(option).accessibilityHidden(true) }
                }
            }
            GeometryReader { geometry in
                switch reading {
                case .apps(let apps) where !apps.isEmpty:
                    VStack(spacing: 2) {
                        ForEach(apps.prefix(max(1, Int((geometry.size.height + 2) / (Self.rowHeight + 2))))) { app in
                            row(app, share: app.value / max(apps[0].value, .leastNonzeroMagnitude), width: geometry.size.width)
                        }
                    }
                case .apps: message("No activity right now")
                case .unavailable: message("Not available on this Mac")
                case nil: message("Measuring…")
                }
            }
        }
    }

    private func symbol(_ option: TopAppsKind) -> some View {
        Image(systemName: option.symbol).font(.system(size: 9, weight: .semibold))
            .foregroundColor(option == kind ? .primary : .secondary)
            .frame(width: 20, height: 16)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(option == kind ? 0.14 : 0)))
            .contentShape(Rectangle())
    }

    private func message(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 10)).foregroundColor(.secondary)
    }

    private func row(_ app: AppUsage, share: Double, width: CGFloat) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.id)).resizable().frame(width: 12, height: 12).accessibilityHidden(true)
            Text(app.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 2)
            if let value = formatted(app.value) { Text(value).monospacedDigit().foregroundColor(.secondary).lineLimit(1).fixedSize() }
        }
        .font(.system(size: 10))
        .padding(.horizontal, 3)
        .frame(width: width, height: Self.rowHeight)
        .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 4).fill(colour.opacity(0.22)).frame(width: max(3, width * CGFloat(min(1, share))))
        }
        .help(app.name)
        .accessibilityElement(children: .combine)
    }

    /// Power has no number: the energy macOS reports per process is only good for ranking.
    private func formatted(_ value: Double) -> String? {
        switch kind {
        case .cpu: return value.formatted(.number.precision(.fractionLength(1))) + "%"
        case .network: return MetricPresentation.formatted(value: value, metric: .download, bits: settings.bandwidthInBits, units: settings.bandwidthUnits)
        case .power: return nil
        }
    }
}
