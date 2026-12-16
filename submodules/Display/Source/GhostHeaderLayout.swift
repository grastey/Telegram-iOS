import UIKit

/// The chat's title and navigation bar must reserve the same height, including the safe
/// space above and below a displaced glass pill. Other navigation titles do not use this.
public struct GhostHeaderLayout: Equatable {
    public let size: CGFloat
    public let spacing: CGFloat
    public let nameSize: CGFloat
    public let statusSize: CGFloat
    public let weight: Int
    public let glassWidth: CGFloat
    public let glassHeight: CGFloat
    public let opacity: CGFloat
    public let blur: CGFloat
    public let radius: CGFloat
    public let backSize: CGFloat
    public let offset: CGPoint
    public let height: CGFloat

    public init(ui: GhostInterface.Snapshot = GhostInterface.current) {
        let scale = min(1.6, max(0.7, ui.factor(.headerSize) * ui.scale(.chat)))
        self.size = scale
        self.spacing = ui.factor(.headerSpacing)
        self.nameSize = min(28.0, max(12.0, 17.0 * ui.textScale * ui.factor(.nameSize)))
        self.statusSize = min(20.0, max(9.0, 12.0 * ui.textScale * ui.factor(.statusSize)))
        self.weight = Int(ui.value(.headerWeight))
        self.glassWidth = scale * ui.factor(.glassWidth)
        self.glassHeight = min(92.0, 44.0 * scale * ui.factor(.glassHeight))
        self.opacity = ui.factor(.headerOpacity)
        self.blur = ui.factor(.headerBlur)
        self.radius = ui.value(.headerRadius)
        self.backSize = min(1.35, max(0.7, ui.factor(.backSize) * scale))
        self.offset = CGPoint(x: ui.value(.headerX), y: ui.value(.headerY))
        // Keep the original 44pt controls and give larger type enough room for both rows.
        let rows = ceil(self.nameSize * 1.24) + ceil(self.statusSize * 1.24) + max(0.0, self.spacing - 1.0) * 5.0 + 4.0
        let minimum = max(44.0, self.glassHeight, rows)
        let reserve = abs(self.offset.y) * 2.0
        self.height = ceil(max(60.0 * scale, minimum + 6.0 + reserve))
    }

    public var nameFont: UIFont {
        switch self.weight {
        case -2: return Font.regular(self.nameSize)
        case -1: return Font.medium(self.nameSize)
        case 1: return Font.bold(self.nameSize)
        case 2: return Font.heavy(self.nameSize)
        default: return Font.semibold(self.nameSize)
        }
    }

    public var statusFont: UIFont {
        switch self.weight {
        case -2: return UIFont.systemFont(ofSize: self.statusSize, weight: .thin)
        case -1: return Font.light(self.statusSize)
        case 1: return Font.medium(self.statusSize)
        case 2: return Font.semibold(self.statusSize)
        default: return Font.regular(self.statusSize)
        }
    }
}
