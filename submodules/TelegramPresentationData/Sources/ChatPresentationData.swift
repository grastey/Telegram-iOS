import Foundation
import UIKit
import Display
import TelegramCore
import TelegramUIPreferences

public final class ChatPresentationThemeData: Equatable {
    public let theme: PresentationTheme
    public let wallpaper: TelegramWallpaper
    
    public init(theme: PresentationTheme, wallpaper: TelegramWallpaper) {
        self.theme = theme
        self.wallpaper = wallpaper
    }
    
    public func withTheme(_ theme: PresentationTheme) -> ChatPresentationThemeData {
        return ChatPresentationThemeData(theme: theme, wallpaper: self.wallpaper)
    }
    
    public static func ==(lhs: ChatPresentationThemeData, rhs: ChatPresentationThemeData) -> Bool {
        return lhs.theme === rhs.theme && lhs.wallpaper == rhs.wallpaper
    }
}

/// Captured with each chat presentation. Async measurement and drawing must
/// use the same values even when the user changes a slider mid-layout.
public struct GhostChatMetrics {
    public let bubbleScale: CGFloat
    public let spacing: CGFloat
    public let serviceScale: CGFloat
    public let timeBase: CGFloat
    public let emojiScale: CGFloat
    public let inlineEmojiScale: CGFloat
    public let reactionScale: CGFloat
    public let dateFontSize: CGFloat
    public let dateHeight: CGFloat

    fileprivate init(fontSize: CGFloat, ui: GhostInterface.Snapshot) {
        let scale = ui.scale(.chat)
        self.bubbleScale = min(2.0, max(0.6, scale * ui.factor(.bubbleSize)))
        self.spacing = scale * ui.factor(.messageSpacing)
        self.serviceScale = min(2.0, max(0.72, ui.textScale * ui.factor(.serviceSize)))
        self.timeBase = min(34.0, max(14.0, fontSize * ui.textScale * ui.factor(.timeSize)))
        self.emojiScale = min(1.8, max(0.5, scale * ui.factor(.emojiSize)))
        self.inlineEmojiScale = ui.factor(.emojiSize)
        self.reactionScale = min(1.8, max(0.65, scale * ui.factor(.reactionSize)))
        let dateScale = ui.factor(.dateSize) * ui.textScale
        let dateFont = min(18.0, floor(fontSize * 13.0 / 17.0))
        self.dateFontSize = min(26.0, max(9.0, dateFont * dateScale))
        self.dateHeight = dateScale == 1.0 ? 20.0 : max(16.0, ceil(Font.medium(self.dateFontSize).lineHeight) + 4.0)
    }

    /// Keep links, mentions, bold runs and custom emoji in service labels.
    public func serviceText(_ source: NSAttributedString?) -> NSAttributedString? {
        guard self.serviceScale != 1.0, let source else { return source }
        let result = NSMutableAttributedString(attributedString: source)
        source.enumerateAttribute(.font, in: NSRange(location: 0, length: source.length)) { value, range, _ in
            if let font = value as? UIFont {
                result.addAttribute(.font, value: font.withSize(font.pointSize * self.serviceScale), range: range)
            }
        }
        return result
    }
}

public final class ChatPresentationData {
    public let ghostMetrics: GhostChatMetrics
    public let theme: ChatPresentationThemeData
    public let fontSize: PresentationFontSize
    public let strings: PresentationStrings
    public let dateTimeFormat: PresentationDateTimeFormat
    public let nameDisplayOrder: PresentationPersonNameOrder
    public let disableAnimations: Bool
    public let largeEmoji: Bool
    public let chatBubbleCorners: PresentationChatBubbleCorners
    public let animatedEmojiScale: CGFloat
    public let isPreview: Bool
    
    public let messageFont: UIFont
    public let messageEmojiFont: UIFont
    public let messageBoldFont: UIFont
    public let messageItalicFont: UIFont
    public let messageBoldItalicFont: UIFont
    public let messageFixedFont: UIFont
    public let messageBlockQuoteFont: UIFont
    
    public init(theme: ChatPresentationThemeData, fontSize: PresentationFontSize, strings: PresentationStrings, dateTimeFormat: PresentationDateTimeFormat, nameDisplayOrder: PresentationPersonNameOrder, disableAnimations: Bool, largeEmoji: Bool, chatBubbleCorners: PresentationChatBubbleCorners, animatedEmojiScale: CGFloat = 1.0, isPreview: Bool = false) {
        self.theme = theme
        self.fontSize = fontSize
        self.strings = strings
        self.dateTimeFormat = dateTimeFormat
        self.nameDisplayOrder = nameDisplayOrder
        self.disableAnimations = disableAnimations
        let ui = GhostInterface.current
        self.ghostMetrics = GhostChatMetrics(fontSize: fontSize.baseDisplaySize, ui: ui)
        var corners = chatBubbleCorners
        let radius = ui.value(.bubbleRadius)
        if radius > 0.0 {
            // The stretchable tail mask has a fixed 33 pt core.
            corners.mainRadius = min(16.0, radius)
            corners.auxiliaryRadius = min(corners.mainRadius, corners.auxiliaryRadius)
        }
        self.chatBubbleCorners = corners
        self.largeEmoji = largeEmoji
        self.isPreview = isPreview
        
        let baseFontSize = min(48.0, max(10.0, fontSize.baseDisplaySize * ui.textScale * ui.factor(.messageText)))
        switch Int(ui.value(.messageWeight)) {
        case -2: self.messageFont = UIFont.systemFont(ofSize: baseFontSize, weight: .thin)
        case -1: self.messageFont = Font.light(baseFontSize)
        case 1: self.messageFont = Font.medium(baseFontSize)
        case 2: self.messageFont = Font.semibold(baseFontSize)
        default: self.messageFont = Font.regular(baseFontSize)
        }
        self.messageEmojiFont = Font.regular(53.0 * self.ghostMetrics.emojiScale)
        self.messageBoldFont = Font.bold(baseFontSize)
        self.messageItalicFont = Font.italic(baseFontSize)
        self.messageBoldItalicFont = Font.semiboldItalic(baseFontSize)
        self.messageFixedFont = Font.monospace(baseFontSize)
        self.messageBlockQuoteFont = Font.regular(baseFontSize - 1.0)
        
        self.animatedEmojiScale = animatedEmojiScale
    }
    
    public func withTheme(_ theme: ChatPresentationThemeData) -> ChatPresentationData {
        return ChatPresentationData(
            theme: self.theme,
            fontSize: self.fontSize,
            strings: self.strings,
            dateTimeFormat: self.dateTimeFormat,
            nameDisplayOrder: self.nameDisplayOrder,
            disableAnimations: self.disableAnimations,
            largeEmoji: self.largeEmoji,
            chatBubbleCorners: self.chatBubbleCorners,
            animatedEmojiScale: self.animatedEmojiScale,
            isPreview: self.isPreview
        )
    }
}

extension ChatPresentationData {
    public convenience init(presentationData: PresentationData) {
        self.init(theme: ChatPresentationThemeData(theme: presentationData.theme, wallpaper: presentationData.chatWallpaper), fontSize: presentationData.chatFontSize, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat, nameDisplayOrder: presentationData.nameDisplayOrder, disableAnimations: true, largeEmoji: presentationData.largeEmoji, chatBubbleCorners: presentationData.chatBubbleCorners)
    }
}
