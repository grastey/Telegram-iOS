import UIKit
import TelegramCore

/// Transparent chat overlay. Particles are seeded across the visible chat immediately.
public final class GhostGramSnowView: UIView {
    private let accountId: Int64
    private var particles: [CALayer] = []
    private var observers: [NSObjectProtocol] = []
    private var appliedMotion = false
    private var appliedLowPower = false
    private var options = GhostGramSnowSettings.Options()
    private var appliedSize = CGSize.zero
    private var appliedOptions: GhostGramSnowSettings.Options?
    private lazy var circleTexture = self.texture(flake: false)
    private lazy var flakeTexture = self.texture(flake: true)

    public var visibleParticleCount: Int { return self.particles.count }

    public init(accountId: Int64) {
        self.accountId = accountId
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.clipsToBounds = true
        for name in [GhostGramSnowSettings.changed, UIApplication.didBecomeActiveNotification,
                     UIApplication.didEnterBackgroundNotification, UIAccessibility.reduceMotionStatusDidChangeNotification,
                     Notification.Name.NSProcessInfoPowerStateDidChange] {
            self.observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
    }

    public required init?(coder: NSCoder) { return nil }

    deinit {
        for observer in self.observers { NotificationCenter.default.removeObserver(observer) }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        self.refresh()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        self.refresh()
    }

    private func texture(flake: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32), format: format).image { context in
            let cg = context.cgContext
            if flake {
                cg.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 1, color: UIColor.black.withAlphaComponent(0.25).cgColor)
                cg.setStrokeColor(UIColor.white.cgColor)
                cg.setLineWidth(1.8)
                cg.setLineCap(.round)
                cg.translateBy(x: 16, y: 16)
                for arm in 0..<6 {
                    cg.saveGState()
                    cg.rotate(by: CGFloat(arm) * .pi / 3)
                    cg.move(to: .zero)
                    cg.addLine(to: CGPoint(x: 0, y: -11))
                    cg.move(to: CGPoint(x: 0, y: -6))
                    cg.addLine(to: CGPoint(x: -3, y: -8))
                    cg.move(to: CGPoint(x: 0, y: -6))
                    cg.addLine(to: CGPoint(x: 3, y: -8))
                    cg.strokePath()
                    cg.restoreGState()
                }
            } else {
                let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.8).cgColor,
                              UIColor.white.withAlphaComponent(0).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.4, 1]) {
                    cg.drawRadialGradient(gradient, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                          endCenter: CGPoint(x: 16, y: 16), endRadius: 14, options: [])
                }
            }
        }
    }

    private func refresh() {
        self.options = GhostGramSnowSettings.options(accountId: self.accountId)
        let visible = self.options.enabled && self.options.density > 0 && self.options.opacity > 0 &&
            self.window != nil && self.bounds.width > 0 && self.bounds.height > 0
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let saving = self.options.saveEnergy && lowPower
        let moving = UIApplication.shared.applicationState == .active &&
            (!UIAccessibility.isReduceMotionEnabled || self.options.animateWithReducedMotion == true)
        guard !visible || self.appliedSize != self.bounds.size || self.appliedOptions != self.options ||
                self.appliedMotion != moving || self.appliedLowPower != lowPower else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for particle in particles { particle.removeFromSuperlayer() }
        particles.removeAll(keepingCapacity: true)
        appliedOptions = nil
        guard visible else { return }
        appliedOptions = options
        appliedSize = bounds.size
        appliedMotion = moving
        appliedLowPower = lowPower

        let area = min(2, max(0.5, Double(bounds.width * bounds.height) / 350_000))
        let count = min(saving ? 65 : 180, max(12, Int((22 + options.density * 135) * area * (saving ? 0.55 : 1))))
        let flake = options.style == 1
        let base = flake ? flakeTexture : circleTexture
        let tint = [UIColor.white, UIColor(red: 0.8, green: 0.9, blue: 1, alpha: 1),
                    UIColor(red: 1, green: 0.93, blue: 0.8, alpha: 1)][options.color]
        // Share one bitmap across the scene. Core Animation handles all movement.
        let image = options.color == 0 ? base : base.withTintColor(tint, renderingMode: .alwaysOriginal)
        let width = Double(bounds.width)
        let height = Double(bounds.height)
        let peak = Float(window?.screen.maximumFramesPerSecond ?? 60)
        let highRefresh = !options.saveEnergy && !lowPower && peak > 60
        func configureRefresh(_ animation: CAAnimation) {
            if #available(iOS 15.0, *), highRefresh {
                animation.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: peak, preferred: peak)
            }
        }
        for _ in 0..<count {
            let depth = Double.random(in: 0...1)
            let diameter = CGFloat((flake ? 12 + options.size * 18 : 2 + options.size * 7) * (0.75 + depth * options.depth * 0.7))
            let particle = CALayer()
            particle.contents = image.cgImage
            particle.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            particle.opacity = Float(options.opacity * (0.6 + depth * 0.4))
            let x = Double.random(in: 0...width)
            let y = Double.random(in: 0...height)
            particle.position = CGPoint(x: CGFloat(x), y: CGFloat(y))
            let angle = Double.random(in: 0...(2 * .pi))
            if flake { particle.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(angle))) }
            layer.addSublayer(particle)
            particles.append(particle)
            guard moving else { continue }
            func animate(_ path: String, _ from: Double, _ to: Double, _ duration: Double, _ phase: Double) {
                let motion = CABasicAnimation(keyPath: path)
                motion.fromValue = from
                motion.toValue = to
                motion.duration = duration
                motion.timeOffset = duration * phase
                motion.repeatCount = .infinity
                motion.timingFunction = CAMediaTimingFunction(name: .linear)
                configureRefresh(motion)
                particle.add(motion, forKey: path)
            }
            let velocity = (16 + options.speed * 64) * (0.65 + depth * options.depth * 0.8)
            animate("position.y", -32, height + 32, (height + 64) / velocity, (y + 32) / (height + 64))
            let wind = options.wind * 28
            if abs(wind) > 0.01 {
                let phase = (x + 52) / (width + 104)
                animate("position.x", wind > 0 ? -52 : width + 52, wind > 0 ? width + 52 : -52,
                        (width + 104) / abs(wind), wind > 0 ? phase : 1 - phase)
            }
            if !saving && options.flutter > 0 {
                let drift = CABasicAnimation(keyPath: "position.x")
                drift.isAdditive = true
                drift.fromValue = -17 * options.flutter
                drift.toValue = 17 * options.flutter
                drift.duration = 4.5
                drift.timeOffset = Double.random(in: 0...9)
                drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                drift.autoreverses = true
                drift.repeatCount = .infinity
                configureRefresh(drift)
                particle.add(drift, forKey: "flutter")
            }
            let spin = options.wind * 0.3 + options.flutter * 0.4
            if flake && !saving && abs(spin) > 0.001 {
                animate("transform.rotation.z", angle, angle + (spin > 0 ? 2 : -2) * Double.pi, 2 * Double.pi / abs(spin), 0)
            }
        }
    }
}
