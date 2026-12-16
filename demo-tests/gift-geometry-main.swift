import CoreGraphics
import Foundation

@main
struct GiftGeometryTests {
    static func main() {
        typealias Card = GhostGiftCardLayout
        let native = Card(style: Card.Style(), baseWidth: 220, availableWidth: 320, radius: 0, hasFile: true, hasRibbon: false, hasButtonIcon: true)
        let label = CGSize(width: 86, height: 18)
        let original = native.arrange(textHeight: 50, creatorHeight: 0, commentHeight: nil, attributeHeights: nil, buttonTitle: label)
        precondition(native.width == 220 && native.contentWidth == 188 && native.radius == 24)
        precondition(original.height == 262 && original.titleY == 151)
        precondition(original.modelY == 16 && original.modelSide == 120)
        precondition(original.buttonSize == CGSize(width: 139, height: 34))
        precondition(original.buttonTitleOrigin == CGPoint(x: 19, y: 8))
        let collectible = native.arrange(textHeight: 50, creatorHeight: 28, commentHeight: nil, attributeHeights: (16, 16, 16), buttonTitle: label)
        precondition(collectible.height == 360 && collectible.buttonY == 108)
        precondition(collectible.firstRowY == 10 && collectible.secondRowY == 32 && collectible.thirdRowY == 54)

        let limits: [CGFloat] = [160, 200, 235, 288, 320, 354, 390, 430, 682]
        let scales: [CGFloat] = [0.64, 0.9, 1, 1.45, 2.1]
        for limit in limits {
            for scale in scales {
                for mask in 0 ..< 256 {
                    let style = Card.Style(
                        size: scale,
                        width: mask & 1 == 0 ? 0.8 : 1.4,
                        height: mask & 2 == 0 ? 0.65 : 1.6,
                        model: mask & 4 == 0 ? 0.65 : 1.6,
                        text: mask & 8 == 0 ? 0.8 : 1.4,
                        button: mask & 16 == 0 ? 0.8 : 1.4,
                        padding: mask & 32 == 0 ? 0.4 : 1.7,
                        textScale: mask & 64 == 0 ? 0.8 : 1.5
                    )
                    let hasIcon = mask & 128 == 0
                    let card = Card(style: style, baseWidth: 220, availableWidth: limit, radius: 48, hasFile: true, hasRibbon: true, hasButtonIcon: hasIcon)
                    precondition(card.width + 4 <= limit && card.contentWidth >= 124)
                    precondition(card.detailWidth * 2 + 6 <= card.contentWidth + 0.001)
                    precondition(card.buttonTitleWidth >= 67.99)
                    let action = CGSize(width: card.buttonTitleWidth, height: ceil(2.4 * card.buttonFont))
                    let caption = ceil(card.titleFont * 1.2 + card.bodyFont * 4.8)
                    let f = card.arrange(textHeight: caption, creatorHeight: 42, commentHeight: nil, attributeHeights: (20, 56, 84), buttonTitle: action)
                    precondition(f.modelSide > 0 && f.modelSide <= card.contentWidth)
                    precondition(f.modelY >= 0 && f.modelY + f.modelSide < f.titleY)
                    precondition(f.firstRowY + 20 < f.secondRowY && f.secondRowY + 56 < f.thirdRowY)
                    precondition(f.thirdRowY + 84 + 42 < f.buttonY)
                    precondition(f.buttonSize.width <= card.contentWidth + 0.001)
                    precondition(f.buttonTitleOrigin.y >= 0 && f.buttonTitleOrigin.y + action.height <= f.buttonSize.height)
                    if hasIcon {
                        precondition(f.buttonTitleOrigin.x + action.width < f.buttonIconFrame.minX)
                        precondition(f.buttonIconFrame.maxX <= f.buttonSize.width + 0.001)
                        precondition(f.buttonIconFrame.minY >= 0)
                    }
                    precondition(f.titleY + caption + f.buttonY + f.buttonSize.height < f.height)
                    let note = card.arrange(textHeight: caption, creatorHeight: 48, commentHeight: 152, attributeHeights: nil, buttonTitle: action)
                    precondition(note.buttonY > 48 + 15 + 152)
                    precondition(note.titleY + caption + note.buttonY + note.buttonSize.height < note.height)
                }
            }
        }
        print("PASS: default gift layout and 11520 card, content and button permutations")
    }
}
