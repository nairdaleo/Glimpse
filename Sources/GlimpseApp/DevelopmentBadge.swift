import SwiftUI

/// "DEV" beside the app name in builds made without a signing certificate; nothing in releases.
struct DevelopmentBadge: View {
    /// Set by scripts/build-app.sh.
    static let isShown = Bundle.main.object(forInfoDictionaryKey: "GlimpseDevelopmentBuild") as? Bool == true && !ScreenshotMode.isOn

    var body: some View {
        if Self.isShown {
            Text(verbatim: "DEV").font(.system(size: 9, weight: .bold)).foregroundColor(.black)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Capsule().fill(Color.orange)).fixedSize()
        }
    }
}
