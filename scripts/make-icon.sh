#!/bin/bash
# Renders packaging/icon/Glimpse.svg into an .icns (default build/Glimpse.icns).
#   scripts/make-icon.sh [output.icns]
# APP_STORE=1 uses the App Store edition's blue bars; DEV_BADGE=1 adds a DEV banner.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-build/Glimpse.icns}"
work="$(mktemp -d)"
iconset="$work/Glimpse.iconset"
mkdir -p "$iconset" "$(dirname "$out")"
svg="$work/Glimpse.svg"
cp packaging/icon/Glimpse.svg "$svg"
if [[ "${APP_STORE:-}" == "1" ]]; then
    sed -i '' -e 's/#30D158/#64D2FF/' -e 's/#FFD60A/#5E5CE6/' -e 's/#BF5AF2/#40C8E0/' "$svg"
fi
swift - "$svg" "$iconset" "${DEV_BADGE:-}" <<'SWIFT'
import AppKit
let args = CommandLine.arguments
guard let svg = NSImage(contentsOfFile: args[1]) else { fatalError("cannot read \(args[1])") }
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        svg.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        if args[3] == "1" {
            // Same 1024-point grid as the SVG, with the origin at the bottom left.
            NSGraphicsContext.current?.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
            NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).addClip()
            NSColor.systemOrange.setFill()
            NSRect(x: 100, y: 100, width: 824, height: 200).fill()
            let text = NSAttributedString(string: "DEV", attributes: [.font: NSFont.systemFont(ofSize: 170, weight: .bold), .foregroundColor: NSColor.black, .kern: 14])
            text.draw(at: NSPoint(x: 512 - text.size().width / 2, y: 200 - text.size().height / 2))
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]).appendingPathComponent(name))
    }
}
SWIFT
iconutil -c icns "$iconset" -o "$out"
rm -rf "$work"
echo "$out"
