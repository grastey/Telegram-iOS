import UIKit
import TelegramCore

/// Drawn inside the wallpaper node, above its artwork and below chat content.
final class GhostGramSnowView: UIView {
    private let accountId: Int64
    private let snow = CAEmitterLayer()
    private var observers: [NSObjectProtocol] = []
    private var appliedOptions: GhostGramSnowSettings.Options?
    private var appliedSize = CGSize.zero
    private var appliedEnergySaving = false

    init(accountId: Int64) {
        self.accountId = accountId
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear
        self.clipsToBounds = true
        self.layer.addSublayer(self.snow)
        for name in [GhostGramSnowSettings.changed, UIApplication.didBecomeActiveNotification,
                     UIApplication.didEnterBackgroundNotification, UIAccessibility.reduceMotionStatusDidChangeNotification,
                     Notification.Name.NSProcessInfoPowerStateDidChange] {
            self.observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
    }

    required init?(coder: NSCoder) { return nil }

    deinit {
        for observer in self.observers { NotificationCenter.default.removeObserver(observer) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.snow.frame = self.bounds
        self.snow.emitterPosition = CGPoint(x: self.bounds.midX, y: -24)
        self.snow.emitterSize = CGSize(width: self.bounds.width + 140, height: 1)
        CATransaction.commit()
        self.refresh()
    }

    private func texture(flake: Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32), format: format).image { context in
            let cg = context.cgContext
            if flake {
                cg.setStrokeColor(UIColor.white.cgColor)
                cg.setLineWidth(1.6)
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
                let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.7).cgColor,
                              UIColor.white.withAlphaComponent(0).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1]) {
                    cg.drawRadialGradient(gradient, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                          endCenter: CGPoint(x: 16, y: 16), endRadius: 14, options: [])
                }
            }
        }.cgImage
    }

    private func refresh() {
        let options = GhostGramSnowSettings.options(accountId: self.accountId)
        guard options.enabled, options.density > 0, options.opacity > 0,
              self.window != nil, self.bounds.height > 0,
              UIApplication.shared.applicationState == .active, !UIAccessibility.isReduceMotionEnabled else {
            self.snow.emitterCells = nil
            self.snow.isHidden = true
            self.appliedOptions = nil
            return
        }
        let energySaving = options.saveEnergy && ProcessInfo.processInfo.isLowPowerModeEnabled
        guard self.appliedOptions != options || self.appliedSize != self.bounds.size ||
              self.appliedEnergySaving != energySaving else { return }
        self.appliedOptions = options
        self.appliedSize = self.bounds.size
        self.appliedEnergySaving = energySaving

        let soft = self.texture(flake: false)
        let flake = self.texture(flake: true)
        let tint = [UIColor.white, UIColor(red: 0.8, green: 0.9, blue: 1, alpha: 1),
                    UIColor(red: 1, green: 0.93, blue: 0.8, alpha: 1)][options.color]
        let baseSpeed = 18 + options.speed * 58
        let lifetime = min(65, Double(self.bounds.height + 100) / baseSpeed * 1.8)
        var cells: [CAEmitterCell] = []
        for index in 0..<3 {
            let distance = Double(index) / 2
            let cell = CAEmitterCell()
            let useFlake = options.style == 1
            cell.contents = useFlake ? flake : soft
            cell.color = tint.cgColor
            cell.birthRate = Float((2 + options.density * 17) * [0.5, 0.3, 0.2][index] * (energySaving ? 0.45 : 1))
            cell.lifetime = Float(lifetime)
            cell.lifetimeRange = 3
            cell.velocity = CGFloat(baseSpeed * (0.65 + distance * options.depth * 0.7))
            cell.velocityRange = CGFloat(baseSpeed * 0.18)
            cell.emissionLongitude = .pi / 2 - CGFloat(options.wind * 0.32)
            cell.emissionRange = CGFloat(0.05 + options.flutter * 0.2)
            cell.xAcceleration = CGFloat(options.wind * 7)
            let diameter = useFlake ? 10 + options.size * 14 : 1.3 + options.size * 5.5
            cell.scale = CGFloat(diameter * (0.7 + distance * options.depth) / 32)
            cell.scaleRange = CGFloat((useFlake ? 1 + options.flutter * 2 : 0.3 + options.flutter * 0.8) / 32)
            cell.alphaRange = 0.12
            cell.alphaSpeed = -Float(options.opacity / (lifetime * 1.5))
            cell.spin = useFlake ? CGFloat(options.wind * 0.3) : 0
            cell.spinRange = useFlake ? CGFloat(options.flutter * 1.3) : 0
            cells.append(cell)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.snow.isHidden = false
        self.snow.opacity = Float(options.opacity)
        self.snow.emitterShape = .line
        self.snow.renderMode = .unordered
        self.snow.emitterCells = cells
        CATransaction.commit()
    }
}
