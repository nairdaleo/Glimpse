import AppKit

/// A ring around the battery meter that pulses while the battery is low.
/// Core Animation runs it, so the menu-bar image is not redrawn for each frame.
final class BatteryHalo: NSView {
    private let ring = CAShapeLayer()
    private var position: [NSLayoutConstraint] = []
    private var shownCentre: CGFloat?
    private var shownPulse: Double?
    private static let margin: CGFloat = 2

    init(in button: NSView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.masksToBounds = false
        ring.fillColor = nil
        ring.lineWidth = 1.5
        ring.shadowOffset = .zero
        ring.shadowRadius = 2
        ring.shadowOpacity = 1
        layer?.addSublayer(ring)
        isHidden = true
        button.addSubview(self)
        centerYAnchor.constraint(equalTo: button.centerYAnchor).isActive = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Clicks belong to the status item.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// `pulse` is the length of one pulse in seconds; 0 is steady. `meter` is in the coordinates of an image of `imageWidth`, which the button centres.
    func show(around meter: CGRect, imageWidth: CGFloat, colour: NSColor, pulse: Double) {
        guard let button = superview else { return }
        let size = CGSize(width: meter.width + Self.margin * 2, height: meter.height + Self.margin * 2)
        let centre = meter.midX - imageWidth / 2
        if shownCentre != centre || ring.bounds.size != size {
            shownCentre = centre
            NSLayoutConstraint.deactivate(position)
            position = [centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: centre),
                        widthAnchor.constraint(equalToConstant: size.width), heightAnchor.constraint(equalToConstant: size.height)]
            NSLayoutConstraint.activate(position)
            ring.frame = CGRect(origin: .zero, size: size)
            ring.path = CGPath(roundedRect: ring.bounds, cornerWidth: 3, cornerHeight: 3, transform: nil)
        }
        ring.strokeColor = colour.cgColor
        ring.shadowColor = colour.cgColor
        isHidden = false
        guard shownPulse != pulse else { return }
        shownPulse = pulse
        ring.removeAllAnimations()
        guard pulse > 0 else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0.15
        fade.duration = pulse / 2
        fade.autoreverses = true
        fade.repeatCount = .infinity
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fade.isRemovedOnCompletion = false
        // Every frame recomposites the menu bar, and a slow fade needs few of them.
        fade.preferredFrameRateRange = pulse < 2 ? CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
        ring.add(fade, forKey: "pulse")
    }

    func hide() {
        guard !isHidden else { return }
        ring.removeAllAnimations()
        shownPulse = nil
        isHidden = true
    }
}
