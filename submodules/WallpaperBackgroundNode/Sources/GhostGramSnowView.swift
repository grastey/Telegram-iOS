import UIKit
import TelegramCore

/// Transparent wallpaper overlay: bubbles and controls remain above the snow.
final class GhostGramSnowView: UIView {
    private let accountId: Int64
    private let snow = CAEmitterLayer()
    private var appliedIntensity = 0
    private static let flakeImage: CGImage? = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12), format: {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return format
    }()).image { _ in
        UIColor.white.setFill()
        UIColor(white: 0.25, alpha: 0.35).setStroke()
        let path = UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 8, height: 8))
        path.lineWidth = 0.7
        path.fill()
        path.stroke()
    }.cgImage
    private var observers: [NSObjectProtocol] = []
    init(accountId: Int64) {
        self.accountId = accountId
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear
        self.layer.addSublayer(self.snow)
        for name in [GhostGramSnowSettings.changed, UIApplication.didBecomeActiveNotification,
                     UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange, UIAccessibility.reduceMotionStatusDidChangeNotification] {
            self.observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
    }
    required init?(coder: NSCoder) { return nil }
    deinit { for observer in self.observers { NotificationCenter.default.removeObserver(observer) } }
    override func didMoveToWindow() { super.didMoveToWindow(); self.refresh() }
    override func layoutSubviews() {
        super.layoutSubviews()
        self.snow.frame = self.bounds
        self.snow.emitterPosition = CGPoint(x: self.bounds.midX, y: -12)
        self.snow.emitterSize = CGSize(width: self.bounds.width + 60, height: 1)
    }
    private func refresh() {
        var intensity = GhostGramSnowSettings.intensity(accountId: self.accountId)
        switch ProcessInfo.processInfo.thermalState {
        case .critical: intensity = 0
        case .serious: intensity = min(intensity, 1)
        case .fair: intensity = min(intensity, 2)
        default: break
        }
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            intensity = min(intensity, 1)
        }
        guard intensity > 0, self.window != nil, UIApplication.shared.applicationState == .active,
              !UIAccessibility.isReduceMotionEnabled else {
            self.appliedIntensity = 0
            self.snow.birthRate = 0
            self.snow.emitterCells = nil
            self.snow.isHidden = true
            return
        }
        guard self.appliedIntensity != intensity else { return }
        self.appliedIntensity = intensity
        self.snow.emitterShape = .line
        self.snow.isHidden = false
        self.snow.renderMode = .unordered
        self.snow.birthRate = 1
        self.snow.emitterCells = (0 ..< 2).map { depth in
            let cell = CAEmitterCell()
            cell.contents = Self.flakeImage
            cell.birthRate = Float(intensity) * (depth == 0 ? 1.2 : 0.6)
            cell.lifetime = 22
            cell.velocity = depth == 0 ? 40 : 55
            cell.velocityRange = 12
            cell.emissionLongitude = .pi / 2
            cell.emissionRange = .pi / 10
            cell.yAcceleration = 1
            cell.xAcceleration = 2
            cell.scale = depth == 0 ? 0.3 : 0.55
            cell.scaleRange = 0.15
            cell.alphaRange = 0.25
            cell.alphaSpeed = -0.018
            return cell
        }
    }
}
