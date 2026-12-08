import UIKit
import TelegramCore

/// Transparent wallpaper overlay: bubbles and controls remain above the snow.
final class GhostGramSnowView: UIView {
    private let accountId: Int64
    private let snow = CAEmitterLayer()
    private var observers: [NSObjectProtocol] = []
    init(accountId: Int64) {
        self.accountId = accountId
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear
        self.layer.addSublayer(self.snow)
        for name in [GhostGramSnowSettings.changed, UIApplication.didBecomeActiveNotification,
                     UIApplication.didEnterBackgroundNotification, UIAccessibility.reduceMotionStatusDidChangeNotification] {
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
        let intensity = GhostGramSnowSettings.intensity(accountId: self.accountId)
        guard intensity > 0, self.window != nil, UIApplication.shared.applicationState == .active,
              !UIAccessibility.isReduceMotionEnabled else {
            self.snow.birthRate = 0
            self.snow.emitterCells = nil
            self.snow.isHidden = true
            return
        }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { context in
            UIColor.white.setFill()
            UIColor(white: 0.25, alpha: 0.35).setStroke()
            let path = UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 8, height: 8))
            path.lineWidth = 0.7
            path.fill(); path.stroke()
        }
        self.snow.emitterShape = .line
        self.snow.isHidden = false
        self.snow.renderMode = .unordered
        self.snow.birthRate = 1
        self.snow.emitterCells = (0 ..< 2).map { depth in
            let cell = CAEmitterCell()
            cell.contents = image.cgImage
            cell.birthRate = Float(intensity) * (depth == 0 ? 3 : 1.5)
            cell.lifetime = 30
            cell.velocity = depth == 0 ? 30 : 48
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
