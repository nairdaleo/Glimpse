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
    /// Set by scripts/build-app.sh for builds without a signing certificate.
    static let isDevelopmentBuild = Bundle.main.object(forInfoDictionaryKey: "GlimpseDevelopmentBuild") as? Bool == true && !ScreenshotMode.isOn

    static func layout(settings: AppSettings, snapshot: Snapshot) -> StatusWidgetLayout {
        let labels = BandwidthReadout(upload: snapshot.readings[.upload]?.value, download: snapshot.readings[.download]?.value, bits: settings.bandwidthInBits, units: settings.bandwidthUnits)
        return StatusWidgetLayout(columnCount: settings.columns.count, scale: settings.columnScale, showBandwidth: settings.showBandwidth, bandwidthWidth: labels.width)
    }

    static func make(settings: AppSettings, snapshot: Snapshot, levels: [ThresholdLevel?], secondaryLevels: [ThresholdLevel?] = [], appearance: NSAppearance, batteryLow: Bool = false, developmentBuild: Bool = false) -> NSImage {
        let labels = BandwidthReadout(upload: snapshot.readings[.upload]?.value, download: snapshot.readings[.download]?.value, bits: settings.bandwidthInBits, units: settings.bandwidthUnits)
        let layout = StatusWidgetLayout(columnCount: settings.columns.count, scale: settings.columnScale, showBandwidth: settings.showBandwidth, bandwidthWidth: labels.width)
        // Low battery: a halo around the widget, then a battery symbol, so colour is never the only cue.
        let inset: CGFloat = batteryLow ? 4 : 0
        let haloWidth = layout.size.width + inset * 2
        let symbolWidth: CGFloat = batteryLow ? 22 : 0
        let size = CGSize(width: haloWidth + symbolWidth + (developmentBuild ? 7 : 0), height: layout.size.height)
        var result = NSImage(size: size)
        appearance.performAsCurrentDrawingAppearance {
            result = NSImage(size: size, flipped: false) { _ in
              appearance.performAsCurrentDrawingAppearance {
                if batteryLow {
                    let alert = settings.monochrome ? NSColor.labelColor : .systemRed
                    let halo = NSBezierPath(roundedRect: CGRect(x: 1, y: 1, width: haloWidth - 2, height: size.height - 2), xRadius: 5, yRadius: 5)
                    alert.withAlphaComponent(0.22).setFill()
                    halo.fill()
                    alert.setStroke()
                    halo.lineWidth = 1.5
                    halo.stroke()
                    // SF Symbols 1 name, available on macOS 12.
                    let symbol = NSImage(systemSymbolName: "battery.25", accessibilityDescription: nil)?
                        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .medium).applying(.init(paletteColors: [alert])))
                    if let symbol {
                        let scale = min(1, 19 / symbol.size.width)
                        let fitted = CGSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
                        symbol.draw(in: CGRect(origin: CGPoint(x: haloWidth + 2, y: (size.height - fitted.height) / 2), size: fitted))
                    }
                }
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current?.cgContext.translateBy(x: inset, y: 0)
                for (index, column) in settings.columns.prefix(layout.meterRects.count).enumerated() {
                    let track = layout.meterRects[index]
                    NSColor.labelColor.withAlphaComponent(0.18).setFill()
                    NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
                    func colour(_ base: MeterColour, level: ThresholdLevel?) -> NSColor {
                        if settings.monochrome { return .labelColor }
                        if level == .critical { return .systemRed }
                        if level == .warning { return .systemYellow }
                        return base.nsColor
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
                if developmentBuild {
                    NSColor.systemOrange.setFill()
                    NSBezierPath(ovalIn: CGRect(x: haloWidth + symbolWidth - inset + 2, y: 14, width: 5, height: 5)).fill()
                }
              }
                return true
            }
        }
        result.isTemplate = false
        return result
    }
}
