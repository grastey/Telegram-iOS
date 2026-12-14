import UIKit
import TelegramCore

/// Transparent chat overlay. Particles are seeded across the visible chat immediately.
public final class GhostGramSnowView: UIView {
    private struct Particle {
        var position: CGPoint
        var depth: Double
        var phase: Double
        var angle: Double
    }

    private final class Ticker: NSObject {
        weak var owner: GhostGramSnowView?
        @objc func step(_ link: CADisplayLink) { self.owner?.tick(link) }
    }

    private let accountId: Int64
    private var particles: [Particle] = []
    private var observers: [NSObjectProtocol] = []
    private var displayLink: CADisplayLink?
    private let ticker = Ticker()
    private var previousTimestamp: CFTimeInterval = 0
    private var elapsed: Double = 0
    private var options = GhostGramSnowSettings.Options()
    private var appliedSize = CGSize.zero
    private var appliedOptions: GhostGramSnowSettings.Options?
    private lazy var circleTexture = self.texture(flake: false)
    private lazy var flakeTexture = self.texture(flake: true)

    public var visibleParticleCount: Int { return self.particles.count }

    public init(accountId: Int64) {
        self.accountId = accountId
        super.init(frame: .zero)
        self.ticker.owner = self
        self.isUserInteractionEnabled = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.clipsToBounds = true
        self.contentMode = .redraw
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
        self.displayLink?.invalidate()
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
        guard visible else {
            self.displayLink?.invalidate()
            self.displayLink = nil
            self.previousTimestamp = 0
            self.particles.removeAll()
            self.appliedOptions = nil
            self.setNeedsDisplay()
            return
        }
        let energySaving = self.options.saveEnergy && ProcessInfo.processInfo.isLowPowerModeEnabled
        let areaScale = min(2, max(0.5, Double(self.bounds.width * self.bounds.height) / 350_000))
        let count = min(260, max(12, Int((22 + self.options.density * 135) * areaScale * (energySaving ? 0.55 : 1))))
        if self.appliedOptions != self.options || self.appliedSize != self.bounds.size || self.particles.count != count {
            self.appliedOptions = self.options
            self.appliedSize = self.bounds.size
            self.particles = (0..<count).map { _ in
                Particle(position: CGPoint(x: CGFloat.random(in: -24...(self.bounds.width + 24)),
                                           y: CGFloat.random(in: -24...(self.bounds.height + 24))),
                         depth: Double.random(in: 0...1), phase: Double.random(in: 0...(2 * .pi)),
                         angle: Double.random(in: 0...(2 * .pi)))
            }
            self.setNeedsDisplay()
        }
        let allowAnimation = !UIAccessibility.isReduceMotionEnabled || self.options.animateWithReducedMotion == true
        if UIApplication.shared.applicationState == .active && allowAnimation {
            if self.displayLink == nil {
                let link = CADisplayLink(target: self.ticker, selector: #selector(Ticker.step(_:)))
                self.displayLink = link
                link.add(to: .main, forMode: .common)
            }
            self.displayLink?.preferredFramesPerSecond = energySaving ? 15 : 30
        } else {
            self.displayLink?.invalidate()
            self.displayLink = nil
            self.previousTimestamp = 0
        }
    }

    private func tick(_ link: CADisplayLink) {
        let delta = self.previousTimestamp == 0 ? 1.0 / 30 : min(0.05, link.timestamp - self.previousTimestamp)
        self.previousTimestamp = link.timestamp
        self.elapsed += delta
        for index in self.particles.indices {
            let depth = 0.65 + self.particles[index].depth * self.options.depth * 0.8
            let flutter = sin(self.elapsed * 0.7 + self.particles[index].phase) * self.options.flutter * 12
            self.particles[index].position.y += CGFloat((16 + self.options.speed * 64) * depth * delta)
            self.particles[index].position.x += CGFloat((self.options.wind * 28 + flutter) * delta)
            self.particles[index].angle += (self.options.wind * 0.3 + self.options.flutter * 0.4) * delta
            if self.particles[index].position.y > self.bounds.height + 28 {
                self.particles[index].position.y = -28
                self.particles[index].position.x = CGFloat.random(in: -24...(self.bounds.width + 24))
            }
            if self.particles[index].position.x < -32 { self.particles[index].position.x = self.bounds.width + 28 }
            if self.particles[index].position.x > self.bounds.width + 32 { self.particles[index].position.x = -28 }
        }
        self.setNeedsDisplay()
    }

    public override func draw(_ rect: CGRect) {
        guard let cg = UIGraphicsGetCurrentContext(), !self.particles.isEmpty else { return }
        let flake = self.options.style == 1
        let image = flake ? self.flakeTexture : self.circleTexture
        let tint = [UIColor.white, UIColor(red: 0.8, green: 0.9, blue: 1, alpha: 1),
                    UIColor(red: 1, green: 0.93, blue: 0.8, alpha: 1)][self.options.color]
        for particle in self.particles {
            let depth = 0.75 + particle.depth * self.options.depth * 0.7
            let diameter = CGFloat((flake ? 12 + self.options.size * 18 : 2 + self.options.size * 7) * depth)
            cg.saveGState()
            cg.translateBy(x: particle.position.x, y: particle.position.y)
            cg.rotate(by: CGFloat(particle.angle))
            let imageRect = CGRect(x: -diameter / 2, y: -diameter / 2, width: diameter, height: diameter)
            image.draw(in: imageRect, blendMode: .normal, alpha: CGFloat(self.options.opacity * (0.6 + particle.depth * 0.4)))
            if self.options.color != 0 {
                cg.setBlendMode(.sourceAtop)
                cg.setFillColor(tint.withAlphaComponent(0.3).cgColor)
                cg.fill(imageRect)
            }
            cg.restoreGState()
        }
    }
}
