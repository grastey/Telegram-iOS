import UIKit

/// Measurement and rendering share this snapshot, including when the composer switches text engines.
public struct GhostComposerLayout: Equatable {
    public let gap: CGFloat
    public let accessorySpacing: CGFloat
    public let mic: CGFloat
    public let attachment: CGFloat
    public let gift: CGFloat
    public let sticker: CGFloat
    public let insets: UIEdgeInsets
    public let panelInset: CGFloat
    public let textScale: CGFloat
    public let opacity: CGFloat
    public let glass: CGFloat

    public init(ui: GhostInterface.Snapshot = GhostInterface.current, width: CGFloat) {
        let scale = ui.scale(.chat)
        // Reserve typing space on narrow phones or beside the side column.
        let maximum = min(1.35, max(1.0, (width - 220.0) / 100.0))
        let spacing = min(1.6, max(0.5, ui.factor(.inputSpacing) * scale))
        self.gap = min(6.0 * maximum + 1.5, 6.0 * spacing)
        self.accessorySpacing = min(4.0, max(0.0, spacing - 1.0) * 6.0)
        self.mic = min(maximum, max(0.7, ui.factor(.micSize) * scale))
        self.attachment = min(maximum, max(0.7, ui.factor(.attachmentSize) * scale))
        self.gift = min(maximum, max(0.7, ui.factor(.giftIconSize) * scale))
        self.sticker = min(maximum, max(0.7, ui.factor(.stickerSize) * scale))
        self.panelInset = min(20.0, max(2.0, 8.0 + (ui.factor(.panelHeight) - 1.0) * 40.0))
        self.opacity = ui.factor(.panelOpacity)
        self.glass = ui.factor(.panelGlass)
        self.textScale = ui.textScale
        // Change the padding, not the editor's measured line height or its caret rect.
        let extra = min(11.0, max(-3.0, (ui.factor(.inputSize) * scale - 1.0) * 20.0))
        self.insets = UIEdgeInsets(top: 5.0 + extra, left: 12.0, bottom: 4.0 + extra, right: 11.0)
    }

    public var attachmentDiameter: CGFloat { return max(40.0, ceil(40.0 * self.attachment)) }
    public var microphoneDiameter: CGFloat { return max(40.0, ceil(40.0 * self.mic)) }

    public func topClearance(for height: CGFloat) -> CGFloat {
        return max(0.0, max(self.microphoneDiameter, self.attachmentDiameter) - height)
    }
}
