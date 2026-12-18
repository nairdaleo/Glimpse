import AppKit
import GlimpseCore

extension MeterColour {
    var nsColor: NSColor {
        switch self {
        case .mint: return .systemTeal
        case .green: return .systemGreen
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .orange: return .systemOrange
        case .pink: return .systemPink
        case .custom(let rgb): return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        }
    }
}

enum MeterImage {
    static func layout(settings: AppSettings, snapshot: Snapshot, haloIndex: Int? = nil) -> StatusWidgetLayout {
        let labels = BandwidthReadout(upload: snapshot.readings[.upload]?.value, download: snapshot.readings[.download]?.value, bits: settings.bandwidthInBits, units: settings.bandwidthUnits)
        let groups = snapshot.coreGroups.map(\.loads.count)
        let cores = Dictionary(uniqueKeysWithValues: settings.columns.indices.filter { settings.columns[$0].showsCores }.map { ($0, groups) })
        return StatusWidgetLayout(columnCount: settings.columns.count, scale: settings.columnScale, showBandwidth: settings.showBandwidth, bandwidthWidth: labels.width, haloIndex: haloIndex, coreGroups: cores)
    }

    static func make(settings: AppSettings, snapshot: Snapshot, levels: [ThresholdLevel?], secondaryLevels: [ThresholdLevel?] = [], appearance: NSAppearance, haloIndex: Int? = nil) -> NSImage {
        let labels = BandwidthReadout(upload: snapshot.readings[.upload]?.value, download: snapshot.readings[.download]?.value, bits: settings.bandwidthInBits, units: settings.bandwidthUnits)
        let layout = layout(settings: settings, snapshot: snapshot, haloIndex: haloIndex)
        var result = NSImage(size: layout.size)
        appearance.performAsCurrentDrawingAppearance {
            result = NSImage(size: layout.size, flipped: false) { _ in
              appearance.performAsCurrentDrawingAppearance {
                for (index, column) in settings.columns.prefix(layout.meterRects.count).enumerated() {
                    let track = layout.meterRects[index]
                    NSColor.labelColor.withAlphaComponent(0.18).setFill()
                    let cores = layout.coreRects[index]
                    for rect in cores ?? [track] { NSBezierPath(roundedRect: rect, xRadius: min(1.5, rect.width / 2), yRadius: min(1.5, rect.width / 2)).fill() }
                    func colour(_ base: MeterColour, level: ThresholdLevel?) -> NSColor {
                        if settings.monochrome { return .labelColor }
                        if level == .critical { return .systemRed }
                        if level == .warning { return .systemYellow }
                        return base.nsColor
                    }
                    if let cores {
                        // The whole meter takes the colour of the combined CPU level.
                        colour(column.colour, level: index < levels.count ? levels[index] : nil).setFill()
                        for (rect, load) in zip(cores, snapshot.coreGroups.flatMap(\.loads)) {
                            let height = max(1, CGFloat(min(100, max(0, load)) / 100) * rect.height)
                            NSBezierPath(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height), xRadius: min(1, height / 2), yRadius: min(1, height / 2)).fill()
                        }
                        continue
                    }
                    if column.isCombinedNetwork {
                        let halves = DuplexGaugeLayout(track: track, upload: snapshot.displayReading(for: .upload, interface: column.networkInterface)?.value,
                                                       download: snapshot.displayReading(for: .download, interface: column.networkInterface)?.value, ceiling: settings.networkCeiling, uploadCeiling: settings.uploadCeiling)
                        let upColour = colour(column.colour, level: index < levels.count ? levels[index] : nil)
                        let downColour = colour(column.secondaryColour, level: index < secondaryLevels.count ? secondaryLevels[index] : nil)
                        for (rect, fill, upper) in [(halves.upload, upColour, true), (halves.download, downColour, false)] {
                            if let rect = rect {
                                if rect.height > 0 { fill.setFill(); NSBezierPath(rect: rect).fill() }
                            } else {
                                // Missing half only: do not hide the other direction's reading.
                                NSColor.secondaryLabelColor.setStroke()
                                let slash = NSBezierPath()
                                let y = track.midY + (upper ? 4 : -4)
                                slash.move(to: CGPoint(x: track.minX + 0.5, y: y - 1))
                                slash.line(to: CGPoint(x: track.maxX - 0.5, y: y + 1))
                                slash.lineWidth = 1
                                slash.stroke()
                            }
                        }
                        NSColor.labelColor.withAlphaComponent(0.55).setStroke()
                        let center = NSBezierPath()
                        center.move(to: CGPoint(x: track.minX, y: track.midY))
                        center.line(to: CGPoint(x: track.maxX, y: track.midY))
                        center.lineWidth = 0.5
                        center.stroke()
                        continue
                    }
                    let raw = snapshot.displayReading(for: column.metric, interface: column.networkInterface)?.value
                    guard let amount = MetricPresentation.normalized(value: raw, metric: column.metric, networkCeiling: settings.networkCeiling(for: column.metric)) else {
                        NSColor.secondaryLabelColor.setStroke()
                        let slash = NSBezierPath()
                        slash.move(to: NSPoint(x: track.minX + 0.5, y: track.midY - 1.5))
                        slash.line(to: NSPoint(x: track.maxX - 0.5, y: track.midY + 1.5))
                        slash.lineWidth = 1
                        slash.stroke()
                        continue
                    }
                    let height = max(1, CGFloat(amount) * track.height)
                    if let bands = column.colourBands, !settings.monochrome, let raw {
                        // Level bands replace warning/critical colouring for this column.
                        let band = bands.colour(for: raw, base: column.colour)
                        let from = band.from.nsColor.usingColorSpace(.sRGB) ?? band.from.nsColor
                        (from.blended(withFraction: CGFloat(band.fraction), of: band.to.nsColor) ?? from).setFill()
                    } else {
                        colour(column.colour, level: index < levels.count ? levels[index] : nil).setFill()
                    }
                    NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: track.width, height: height), xRadius: 1.2, yRadius: 1.2).fill()
                }
                for (text, row) in [(labels.upload, layout.uploadRect), (labels.download, layout.downloadRect)] {
                    guard let row = row else { continue }
                    // Center each line's actual measured bounds in its allocated half.
                    let y = row.midY - text.size().height / 2
                    text.draw(at: CGPoint(x: row.minX, y: y))
                }
              }
                return true
            }
        }
        result.isTemplate = false
        return result
    }
}
