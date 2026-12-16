import CoreGraphics
import Foundation

/// Shared by the async measurement and the apply pass. Coordinates are relative to
/// the inside of the native media background, which extends 2 pt past each edge.
struct GhostGiftCardLayout {
    struct Style: Equatable {
        var size: CGFloat = 1
        var width: CGFloat = 1
        var height: CGFloat = 1
        var model: CGFloat = 1
        var text: CGFloat = 1
        var button: CGFloat = 1
        var padding: CGFloat = 1
        var textScale: CGFloat = 1
    }

    struct Frames {
        var height: CGFloat
        var modelY: CGFloat
        var modelSide: CGFloat
        var titleY: CGFloat
        var firstRowY: CGFloat
        var secondRowY: CGFloat
        var thirdRowY: CGFloat
        var buttonY: CGFloat
        var buttonSize: CGSize
        var buttonTitleOrigin: CGPoint
        var buttonIconFrame: CGRect
    }

    private let style: Style
    private let hasFile: Bool
    private let hasRibbon: Bool
    private let padding: CGFloat
    private let buttonInset: CGFloat
    private let buttonIconSide: CGFloat
    private let iconSpace: CGFloat
    let customized: Bool
    let width: CGFloat
    let contentWidth: CGFloat
    let buttonTitleWidth: CGFloat
    let radius: CGFloat

    var detailWidth: CGFloat {
        return self.customized ? max(1, (self.contentWidth - 6) / 2) : self.contentWidth * 0.7
    }

    var bodyFont: CGFloat { return max(10, 13 * self.style.text * self.style.textScale) }
    var titleFont: CGFloat { return max(11, 15 * self.style.text * self.style.textScale) }
    var creatorFont: CGFloat { return max(10, 12 * self.style.text * self.style.textScale) }
    var buttonFont: CGFloat { return max(11, 15 * self.style.button * self.style.textScale) }

    init(style: Style, baseWidth: CGFloat, availableWidth: CGFloat, radius: CGFloat, hasFile: Bool, hasRibbon: Bool, hasButtonIcon: Bool) {
        self.style = style
        self.hasFile = hasFile
        self.hasRibbon = hasRibbon
        let customized = style != Style()
        self.customized = customized
        let requestedWidth = baseWidth * style.size * style.width
        // A transient zero constraint is possible during preview transitions.
        let limit = availableWidth > 4 ? max(96, availableWidth - 4) : baseWidth
        let width = customized ? min(limit, max(144, requestedWidth)) : baseWidth
        self.width = width
        self.radius = min(width / 2, radius > 0 ? radius : 24)

        // Reserve room for an avatar, the tail of a comment bubble and a line of
        // text even with maximum padding on the narrowest supported phone.
        let padding = max(0.35, min(2.5, style.size * style.padding))
        self.padding = padding
        let inset = min(16 * padding, max(0, (width - 124) / 2))
        let contentWidth = max(1, width - 2 * inset)
        self.contentWidth = contentWidth

        let buttonScale = min(2, style.button * style.size)
        let icon = hasButtonIcon ? min(20 * buttonScale, contentWidth / 4) : 0
        self.buttonIconSide = icon
        let iconSpace: CGFloat = hasButtonIcon ? (customized ? icon + 4 : 15) : 0
        self.iconSpace = iconSpace
        let buttonInset = min(19 * buttonScale, max(0, (contentWidth - iconSpace - 68) / 2))
        self.buttonInset = buttonInset
        self.buttonTitleWidth = customized ? max(1, contentWidth - 2 * buttonInset - iconSpace) : contentWidth
    }

    /// Use measured text heights instead of scaling the view or clipping content.
    /// A small height request compresses the illustration before any text or hits.
    func arrange(
        textHeight: CGFloat,
        creatorHeight: CGFloat,
        commentHeight: CGFloat?,
        attributeHeights: (CGFloat, CGFloat, CGFloat)?,
        buttonTitle: CGSize?,
        story: Bool = false,
        theme: Bool = false
    ) -> Frames {
        let buttonLabel = buttonTitle ?? .zero
        let buttonScale = min(2, self.style.button * self.style.size)
        let buttonHeight = self.customized ? max(28, 34 * buttonScale, buttonLabel.height + 12 * buttonScale) : 34
        let buttonWidth = buttonLabel.width + self.buttonInset * 2 + self.iconSpace
        let buttonSize = CGSize(width: buttonWidth, height: buttonHeight)
        let buttonLabelY: CGFloat = self.customized ? floor((buttonHeight - buttonLabel.height) / 2) : 8
        let iconX = self.customized ? self.buttonInset + buttonLabel.width + 4 : buttonWidth - 33
        let buttonIcon = CGRect(x: iconX, y: (buttonHeight - self.buttonIconSide) / 2, width: self.buttonIconSide, height: self.buttonIconSide)

        let rows = attributeHeights ?? (0, 0, 0)
        let rowGap = max(3, 6 * self.padding)
        let first: CGFloat = 10
        let second = self.customized ? first + rows.0 + rowGap : 32
        let third = self.customized ? second + rows.1 + rowGap : 54
        var buttonY: CGFloat = 10
        var extra: CGFloat = 0
        if let commentHeight {
            buttonY = creatorHeight + commentHeight + 33
            extra = creatorHeight + commentHeight + 26
        } else if attributeHeights != nil {
            buttonY = creatorHeight + (self.customized ? third + rows.2 + 10 : 80)
            extra = creatorHeight + 70
        }

        var side: CGFloat = self.hasFile ? 120 : 160
        var modelY: CGFloat = self.hasFile ? 16 : -16
        var titleY: CGFloat = 151
        let nativeAction: CGFloat = buttonTitle != nil ? 48 : (story ? 12 : 0)
        var height = textHeight + 164 + extra + nativeAction - (theme ? 31 : 0)

        if self.customized {
            side = min(self.contentWidth, side * self.style.size * self.style.model)
            modelY = self.hasFile ? 16 * self.padding : 0
            if self.hasRibbon {
                // Keep the top-right diagonal label clear of the animated model.
                modelY = max(modelY, 14 + max(0, 58 - (self.width - side) / 2))
            }
            let modelGap = max(5, (self.hasFile ? 15 : 7) * self.padding)
            let actionEnd = buttonY + (buttonTitle == nil ? 0 : buttonHeight)
            let bottom = max(10, 21 * self.padding)
            let fixed = modelY + modelGap + textHeight + actionEnd + bottom - 4
            let preferred = (fixed + side) * self.style.height
            side = min(side, max(44, preferred - fixed))
            let slack = max(0, preferred - fixed - side)
            modelY += slack / 2
            titleY = modelY + side + modelGap
            height = fixed + side + slack
        }

        return Frames(
            height: height,
            modelY: modelY,
            modelSide: side,
            titleY: titleY,
            firstRowY: first,
            secondRowY: second,
            thirdRowY: third,
            buttonY: buttonY,
            buttonSize: buttonSize,
            buttonTitleOrigin: CGPoint(x: self.buttonInset, y: buttonLabelY),
            buttonIconFrame: buttonIcon
        )
    }
}
