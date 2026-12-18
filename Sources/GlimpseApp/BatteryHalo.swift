import AppKit

/// A ring around the battery meter that slowly breathes while the battery is low.
/// Core Animation runs it, so the menu-bar image is not redrawn for each frame.
final class BatteryHalo: NSView {
    private let ring = CAShapeLayer()
    private var position: [NSLayoutConstraint] = []
    private var shownCentre: CGFloat?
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

    /// `meter` is in the coordinates of an image of `imageWidth`, which the button centres.
    func show(around meter: CGRect, imageWidth: CGFloat, colour: NSColor, steady: Bool) {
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
        if steady {
            ring.removeAllAnimations()
        } else if ring.animation(forKey: "breathe") == nil {
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.15
            breathe.toValue = 1
            breathe.duration = 1.8
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.isRemovedOnCompletion = false
            // A slow fade needs few frames; every one recomposites the menu bar.
            breathe.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
            ring.add(breathe, forKey: "breathe")
        }
    }

    func hide() {
        guard !isHidden else { return }
        ring.removeAllAnimations()
        isHidden = true
    }
}
