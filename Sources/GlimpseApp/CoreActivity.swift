import SwiftUI
import GlimpseCore

extension CoreKind {
    var title: String {
        switch self {
        case .performance: return String(localized: "Performance")
        case .efficiency: return String(localized: "Efficiency")
        }
    }
    /// For groups too narrow for the full name, such as two efficiency cores of ten.
    var shortTitle: String { self == .performance ? "P" : "E" }
}

extension CoreGroup {
    /// "Performance 23%", or nil for the only, unnamed group.
    var summary: String? { kind.map { "\($0.title) \(Int(average.rounded()))%" } }
}

/// A bar for every core, performance and efficiency cores apart, with each
/// core's percentage when there is room for it.
struct CoreActivity: View {
    let groups: [CoreGroup]
    let colour: Color
    let labelled: Bool

    private let gap: CGFloat = 2
    private let groupGap: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            let count = groups.reduce(0) { $0 + $1.loads.count }
            let gaps = CGFloat(count - groups.count) * gap + CGFloat(groups.count - 1) * groupGap
            let bar = max(1, (geometry.size.width - gaps) / CGFloat(max(1, count)))
            HStack(alignment: .bottom, spacing: groupGap) {
                ForEach(groups.indices, id: \.self) { index in
                    group(groups[index], bar: bar, numbered: labelled && bar >= 14 && geometry.size.height >= 48)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(groups.map { group in
            ([group.summary ?? String(localized: "CPU cores")] + group.loads.map { "\(Int($0.rounded()))%" }).joined(separator: ", ")
        }.joined(separator: ". "))
    }

    private func group(_ group: CoreGroup, bar: CGFloat, numbered: Bool) -> some View {
        let width = CGFloat(group.loads.count) * (bar + gap) - gap
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(group.loads.indices, id: \.self) { core in
                    VStack(spacing: 2) {
                        if numbered {
                            Text("\(Int(group.loads[core].rounded()))").font(.system(size: 8)).monospacedDigit()
                                .foregroundColor(.secondary).lineLimit(1).fixedSize()
                        }
                        GeometryReader { geometry in
                            ZStack(alignment: .bottom) {
                                Capsule().fill(colour.opacity(0.22))
                                Capsule().fill(colour)
                                    .frame(height: max(2, geometry.size.height * CGFloat(min(1, max(0, group.loads[core] / 100)))))
                            }
                        }
                    }.frame(width: bar)
                }
            }
            if labelled, let kind = group.kind, let summary = group.summary {
                Text(width >= 70 ? summary : "\(kind.shortTitle) \(Int(group.average.rounded()))%")
                    .font(.system(size: 9)).monospacedDigit().foregroundColor(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }.frame(width: width, alignment: .leading)
    }
}
