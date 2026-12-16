import ComponentFlow
import Display
import GlassBackgroundComponent
import UIKit

/// A small, local sample. No account content, network, display link or message history is needed.
final class GhostInterfacePreview: UIView {
    private let group: GhostInterface.Section
    private var draft = GhostInterface.current
    private var focus: GhostInterface.Key?
    private let canvas = UIView()
    private let gradient = CAGradientLayer()
    private let glass = GlassBackgroundView()
    private var labels: [UILabel] = []
    private var icons: [UIImageView] = []
    private var labelIndex = 0
    private var iconIndex = 0

    init(group: GhostInterface.Section) {
        self.group = group
        super.init(frame: .zero)
        self.layer.cornerRadius = 20
        self.clipsToBounds = true
        self.gradient.startPoint = CGPoint(x: 0, y: 0)
        self.gradient.endPoint = CGPoint(x: 1, y: 1)
        self.layer.addSublayer(self.gradient)
        self.addSubview(self.canvas)
        self.canvas.addSubview(self.glass)
        self.isUserInteractionEnabled = false
        self.isAccessibilityElement = true
        self.accessibilityLabel = "Пример · \(group.rawValue)"
    }

    required init?(coder: NSCoder) { return nil }

    func update(_ snapshot: GhostInterface.Snapshot, focus: GhostInterface.Key?) {
        self.draft = snapshot
        self.focus = focus
        self.setNeedsLayout()
    }

    private func label(_ text: String, frame: CGRect, font: UIFont, color: UIColor = .label, fill: UIColor = .clear, radius: CGFloat = 0) {
        if self.labelIndex == self.labels.count {
            let view = UILabel()
            view.textAlignment = .center
            view.clipsToBounds = true
            view.adjustsFontSizeToFitWidth = true
            view.minimumScaleFactor = 0.5
            self.canvas.addSubview(view)
            self.labels.append(view)
        }
        let view = self.labels[self.labelIndex]
        self.labelIndex += 1
        view.isHidden = false
        view.font = font
        view.text = text
        view.textColor = color
        view.frame = frame
        view.backgroundColor = fill
        view.layer.cornerRadius = min(radius, frame.height / 2)
    }

    private func icon(_ symbol: String, x: CGFloat, y: CGFloat, size: CGFloat) {
        if self.iconIndex == self.icons.count {
            let view = UIImageView()
            view.contentMode = .scaleAspectFit
            self.canvas.addSubview(view)
            self.icons.append(view)
        }
        let view = self.icons[self.iconIndex]
        self.iconIndex += 1
        view.isHidden = false
        view.image = UIImage(systemName: symbol)
        view.tintColor = .label
        view.frame = CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size)
    }

    private func material(_ rect: CGRect, radius: CGFloat, opacity: CGFloat, intensity: CGFloat) {
        let dark = self.traitCollection.userInterfaceStyle == .dark
        let tint = GlassBackgroundView.TintColor(kind: .panel).chatGlass(isDark: dark, opacity: opacity, intensity: intensity)
        self.glass.isHidden = false
        self.glass.frame = rect
        self.glass.update(size: rect.size, cornerRadius: min(radius, rect.height / 2), isDark: dark, tintColor: tint, transition: .immediate)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard self.bounds.width > 0, self.bounds.height > 0 else { return }
        let dark = self.traitCollection.userInterfaceStyle == .dark
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.gradient.frame = self.bounds
        self.gradient.colors = dark ? [UIColor(red: 0.08, green: 0.18, blue: 0.32, alpha: 1).cgColor, UIColor(red: 0.16, green: 0.35, blue: 0.4, alpha: 1).cgColor] : [UIColor(red: 0.59, green: 0.78, blue: 1, alpha: 1).cgColor, UIColor(red: 0.72, green: 0.94, blue: 0.89, alpha: 1).cgColor]
        CATransaction.commit()
        self.labelIndex = 0
        self.iconIndex = 0
        self.glass.isHidden = self.group != .header && self.group != .panel
        let ui = self.draft
        let scale = ui.scale(.chat)
        let text = ui.textScale
        let background = UIColor.secondarySystemGroupedBackground
        let shade = UIColor.black.withAlphaComponent(0.28)
        let width: CGFloat = 390
        let cx = width / 2
        var height: CGFloat = 146
        let middle = height / 2
        switch self.group {
        case .header:
            let h = GhostHeaderLayout(ui: ui)
            let avatar = min(58, 40 * h.size * ui.factor(.avatarSize))
            let y = middle + h.offset.y
            let x = cx + h.offset.x
            let space = max(0, h.spacing - 0.5) * 4
            let name = ceil(h.nameFont.lineHeight)
            let status = ceil(h.statusFont.lineHeight)
            let pillHeight = max(name + status + space + 6, h.glassHeight)
            let pillWidth = min(246 - 2 * abs(h.offset.x), max(110, 175 * h.glassWidth))
            let pill = CGRect(x: x - pillWidth / 2, y: y - pillHeight / 2, width: pillWidth, height: pillHeight)
            self.material(pill, radius: h.radius > 0 ? h.radius : pillHeight / 2, opacity: h.opacity, intensity: h.blur)
            let top = y - (name + status + space) / 2
            self.label("Алекс", frame: CGRect(x: pill.minX, y: top, width: pillWidth, height: name), font: h.nameFont)
            self.label("в сети", frame: CGRect(x: pill.minX, y: top + name + space, width: pillWidth, height: status), font: h.statusFont, color: .systemBlue)
            self.icon("chevron.left", x: 34, y: middle, size: 23 * h.backSize)
            self.label("А", frame: CGRect(x: 354 - avatar / 2, y: middle - avatar / 2, width: avatar, height: avatar), font: .boldSystemFont(ofSize: avatar / 2), color: .white, fill: .systemIndigo, radius: avatar / 2)
        case .gift, .nft:
            let nft = self.group == .nft
            let zoom = ui.factor(nft ? .nftSize : .giftSize) * scale
            let content = ui.factor(nft ? .nftText : .giftText) * text
            let pad = 12 * zoom * ui.factor(nft ? .nftPadding : .giftPadding)
            let cardWidth = min(368, max(144, 216 * zoom * ui.factor(nft ? .nftWidth : .giftWidth)))
            let side = min(cardWidth - 2 * pad, 100 * zoom * ui.factor(nft ? .nftModel : .giftModel))
            let button = ui.factor(nft ? .nftButton : .giftButton)
            let buttonHeight = max(34 * zoom * button, 22 * text * button + 8)
            let caption = 22 * content
            let minimum = side + caption + buttonHeight + 3 * pad
            let cardHeight = max(minimum, 212 * zoom * ui.factor(nft ? .nftHeight : .giftHeight))
            let radius = ui.value(nft ? .nftRadius : .giftRadius)
            height = max(246, cardHeight + 12)
            let card = CGRect(x: cx - cardWidth / 2, y: (height - cardHeight) / 2, width: cardWidth, height: cardHeight)
            self.label("", frame: card, font: .systemFont(ofSize: 12), fill: shade, radius: radius == 0 ? 24 : radius)
            let y = card.minY + pad + (cardHeight - minimum) / 2
            self.label(nft ? "💎" : "🧸", frame: CGRect(x: cx - side / 2, y: y, width: side, height: side), font: .systemFont(ofSize: side * 0.8))
            self.label(nft ? "Коллекционный" : "Подарок", frame: CGRect(x: card.minX + pad, y: y + side, width: cardWidth - 2 * pad, height: caption), font: .boldSystemFont(ofSize: 15 * content), color: .white)
            let buttonWidth = min(cardWidth - 2 * pad, 134 * zoom * button)
            self.label("Посмотреть", frame: CGRect(x: cx - buttonWidth / 2, y: y + side + caption + pad, width: buttonWidth, height: buttonHeight), font: .boldSystemFont(ofSize: 14 * text * button), color: .white, fill: shade, radius: buttonHeight / 2)
        case .messages:
            let weight: [UIFont.Weight] = [.light, .regular, .regular, .medium, .bold]
            let font = UIFont.systemFont(ofSize: 17 * text * ui.factor(.messageText), weight: weight[ui.number(.messageWeight) + 2])
            let bubble = scale * ui.factor(.bubbleSize)
            let radius = ui.value(.bubbleRadius)
            let spacing = ui.factor(.messageSpacing) * 6
            let date = 12 * text * ui.factor(.dateSize)
            let service = 12 * text * ui.factor(.serviceSize)
            let emoji = 26 * scale * ui.factor(.emojiSize)
            let time = 11 * text * ui.factor(.timeSize)
            let reaction = 22 * scale * ui.factor(.reactionSize)
            let bh = max(36 * bubble, font.lineHeight + 10 * bubble, time * 1.3 + 8)
            let bw = min(272, max(186 * bubble, font.pointSize * 4.4 + 3.5 * time + 24))
            var y: CGFloat = 4
            self.label("Сегодня", frame: CGRect(x: cx - 65, y: y, width: 130, height: date * 1.7), font: .systemFont(ofSize: date), color: .white, fill: shade, radius: 30)
            y += date * 1.7 + spacing
            self.label("Чат создан", frame: CGRect(x: cx - 86, y: y, width: 172, height: service * 1.7), font: .systemFont(ofSize: service), color: .white, fill: shade, radius: 30)
            y += service * 1.7 + spacing
            self.label("", frame: CGRect(x: 20, y: y, width: bw, height: bh), font: font, fill: background, radius: radius == 0 ? 16 : radius)
            self.label("Привет!", frame: CGRect(x: 24, y: y, width: bw - 4 * time - 9, height: bh), font: font)
            self.label("12:34", frame: CGRect(x: 14 + bw - 4 * time, y: y, width: 4 * time, height: bh), font: .systemFont(ofSize: time), color: .secondaryLabel)
            self.label("👋", frame: CGRect(x: 304, y: y, width: 80, height: max(bh, emoji * 1.3)), font: .systemFont(ofSize: emoji))
            y += bh + spacing
            self.label("❤️ 2", frame: CGRect(x: 30, y: y, width: reaction * 2.6, height: reaction), font: .systemFont(ofSize: reaction * 0.58), fill: background, radius: reaction / 2)
            height = max(150, y + reaction + 5)
        case .panel:
            let field = max(30, 42 * scale * ui.factor(.inputSize))
            let panel = max(field + 10, 60 * scale * ui.factor(.panelHeight))
            let gap = min(52, max(34, 38 * ui.factor(.inputSpacing) * scale))
            let surface = CGRect(x: 4, y: middle - panel / 2, width: 382, height: panel)
            self.material(surface, radius: panel / 2, opacity: ui.factor(.panelOpacity), intensity: ui.factor(.panelGlass))
            self.label("Сообщение", frame: CGRect(x: gap + 10, y: middle - field / 2, width: width - 4 * gap - 20, height: field), font: .systemFont(ofSize: 15 * text), color: .secondaryLabel, fill: background, radius: field / 2)
            let controls: [(String, CGFloat, GhostInterface.Key)] = [("paperclip", 10 + gap / 2, .attachmentSize), ("gift", width - 10 - 2.5 * gap, .giftIconSize), ("face.smiling", width - 10 - 1.5 * gap, .stickerSize), ("mic", width - 10 - gap / 2, .micSize)]
            for (symbol, x, key) in controls {
                self.icon(symbol, x: x, y: middle, size: min(gap - 4, 23 * scale * ui.factor(key)))
            }
        case .scale:
            let examples: [(String, GhostInterface.Area, GhostInterface.Key, String)] = [
                ("Чаты", .chatList, .chatListScale, "bubble.left.and.bubble.right.fill"),
                ("Профиль", .profile, .profileScale, "person.crop.circle"),
                ("Настройки", .settings, .settingsScale, "gearshape.fill"),
                ("Чат", .chat, .chatScale, "bubble.left.fill")
            ]
            for (index, entry) in examples.enumerated() {
                let x = CGFloat(index) * 96 + 51
                let size = 55 * ui.scale(entry.1)
                self.label("", frame: CGRect(x: x - size / 2, y: 51 - size / 2, width: size, height: size), font: .systemFont(ofSize: 12), fill: self.focus == entry.2 ? .systemTeal : background, radius: size * 0.3)
                self.icon(entry.3, x: x, y: 51, size: size * 0.55)
                self.label(entry.0, frame: CGRect(x: x - 46, y: 95, width: 92, height: 35), font: .systemFont(ofSize: 14 * text, weight: .medium))
            }
        }
        for view in self.labels.dropFirst(self.labelIndex) { view.isHidden = true }
        for view in self.icons.dropFirst(self.iconIndex) { view.isHidden = true }
        let fit = min(self.bounds.width / width, self.bounds.height / height)
        self.canvas.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        self.canvas.center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        self.canvas.transform = CGAffineTransform(scaleX: fit, y: fit)
    }
}
