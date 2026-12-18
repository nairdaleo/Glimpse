import Foundation
import GlimpseCore

/// One coordinate system for the meters and both text rows; NSButton never lays
/// out a multiline title independently from its image.
struct StatusWidgetLayout {
    let size: CGSize
    let meterRects: [CGRect]
    /// One rect per core, in `coreGroups` order, for each meter that shows every core.
    let coreRects: [Int: [CGRect]]
    let uploadRect: CGRect?
    let downloadRect: CGRect?

    init(columnCount: Int, scale: Double, showBandwidth: Bool, bandwidthWidth: CGFloat = 50, haloIndex: Int? = nil, coreGroups: [Int: [Int]] = [:]) {
        let count = min(8, max(1, columnCount))
        let factor = CGFloat(scale.isFinite ? min(1.5, max(0.75, scale)) : 1)
        let width = 4 * factor
        let gap = 2 * factor
        // Room for the low battery halo on both sides of its meter.
        let room: CGFloat = haloIndex == nil ? 0 : 4
        var meters: [CGRect] = [], cores: [Int: [CGRect]] = [:]
        var x: CGFloat = 1
        for index in 0..<count {
            if index == haloIndex { x += room }
            let start = x
            if let groups = coreGroups[index], !groups.isEmpty {
                // Thin bars 1 pt apart, with a wider gap between performance and efficiency cores.
                var rects: [CGRect] = []
                for size in groups {
                    for _ in 0..<size {
                        rects.append(CGRect(x: x, y: 3, width: 2 * factor, height: 16))
                        x += 3 * factor
                    }
                    x += 2 * factor
                }
                x -= 3 * factor
                cores[index] = rects
            } else {
                x += width
            }
            meters.append(CGRect(x: start, y: 3, width: x - start, height: 16))
            if index == haloIndex { x += room }
            x += gap
        }
        meterRects = meters
        coreRects = cores
        let metersWidth = x - gap + 1
        if showBandwidth {
            let textX = metersWidth + 7
            let textWidth = max(1, bandwidthWidth.isFinite ? bandwidthWidth : 50)
            uploadRect = CGRect(x: textX, y: 11, width: textWidth, height: 11)
            downloadRect = CGRect(x: textX, y: 0, width: textWidth, height: 11)
            size = CGSize(width: textX + textWidth, height: 22)
        } else {
            uploadRect = nil
            downloadRect = nil
            size = CGSize(width: metersWidth, height: 22)
        }
    }
}

struct DuplexGaugeLayout {
    let upload: CGRect?
    let download: CGRect?

    init(track: CGRect, upload: Double?, download: Double?, ceiling: Double, uploadCeiling: Double? = nil) {
        let half = max(0, (track.height - 1) / 2)
        func amount(_ value: Double?, metric: MetricID) -> CGFloat? {
            guard let value = value, value >= 0,
                  let normalized = MetricPresentation.normalized(value: value, metric: metric, networkCeiling: metric == .upload ? (uploadCeiling ?? ceiling) : ceiling) else { return nil }
            return CGFloat(normalized) * half
        }
        self.upload = amount(upload, metric: .upload).map { CGRect(x: track.minX, y: track.midY + 0.5, width: track.width, height: $0) }
        self.download = amount(download, metric: .download).map { CGRect(x: track.minX, y: track.midY - 0.5 - $0, width: track.width, height: $0) }
    }
}
