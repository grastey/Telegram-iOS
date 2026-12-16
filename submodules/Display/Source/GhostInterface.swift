import Foundation

/// A device-local appearance profile. Renderers read one immutable snapshot per layout pass.
public enum GhostInterface {
    public enum Section: String, CaseIterable {
        case scale = "Масштаб"
        case header = "Шапка чата"
        case gift = "Обычные подарки"
        case nft = "Коллекционные подарки"
        case messages = "Сообщения"
        case panel = "Панель ввода"

        public var keys: [Key] {
            switch self {
            case .scale: return [.appScale, .chatListScale, .profileScale, .settingsScale, .chatScale, .textScale]
            case .header: return [.headerSize, .glassWidth, .glassHeight, .nameSize, .statusSize, .headerWeight, .avatarSize, .headerSpacing, .headerX, .headerY, .headerOpacity, .headerBlur, .headerRadius, .backSize]
            case .gift: return [.giftSize, .giftModel, .giftWidth, .giftHeight, .giftText, .giftButton, .giftPadding, .giftRadius]
            case .nft: return [.nftSize, .nftModel, .nftWidth, .nftHeight, .nftText, .nftButton, .nftPadding, .nftRadius]
            case .messages: return [.messageText, .messageWeight, .bubbleSize, .bubbleRadius, .messageSpacing, .timeSize, .reactionSize, .emojiSize, .serviceSize, .dateSize]
            case .panel: return [.inputSize, .micSize, .giftIconSize, .attachmentSize, .stickerSize, .inputSpacing, .panelHeight, .panelOpacity, .panelGlass]
            }
        }
    }

    public enum Area {
        case chatList, profile, settings, chat
    }

    public enum Key: String, CaseIterable {
        case appScale, chatListScale, profileScale, settingsScale, chatScale, textScale
        case headerSize, glassWidth, glassHeight, nameSize, statusSize, headerWeight, avatarSize, headerSpacing
        case headerX, headerY, headerOpacity, headerBlur, headerRadius, backSize
        case giftSize, giftModel, giftWidth, giftHeight, giftText, giftButton, giftPadding, giftRadius
        case nftSize, nftModel, nftWidth, nftHeight, nftText, nftButton, nftPadding, nftRadius
        case messageText, messageWeight, bubbleSize, bubbleRadius, messageSpacing, timeSize, reactionSize, emojiSize, serviceSize, dateSize
        case inputSize, micSize, giftIconSize, attachmentSize, stickerSize, inputSpacing, panelHeight, panelOpacity, panelGlass

        public var title: String {
            switch self {
            case .appScale: return "Интерфейс"
            case .chatListScale: return "Список чатов"
            case .profileScale: return "Профили"
            case .settingsScale: return "Настройки"
            case .chatScale: return "Чат"
            case .textScale: return "Текст"
            case .headerSize: return "Размер шапки"
            case .glassWidth: return "Ширина Liquid Glass"
            case .glassHeight: return "Высота Liquid Glass"
            case .nameSize: return "Имя"
            case .statusSize: return "Статус"
            case .headerWeight, .messageWeight: return "Жирность текста"
            case .avatarSize: return "Аватар"
            case .headerSpacing: return "Расстояние между элементами"
            case .headerX: return "Сдвиг по горизонтали"
            case .headerY: return "Сдвиг по вертикали"
            case .headerOpacity, .panelOpacity: return "Непрозрачность"
            case .headerBlur: return "Размытие"
            case .headerRadius, .giftRadius, .nftRadius, .bubbleRadius: return "Радиус углов"
            case .backSize: return "Кнопка «Назад»"
            case .giftSize, .nftSize: return "Размер карточки"
            case .giftModel, .nftModel: return "Анимация подарка"
            case .giftWidth, .nftWidth: return "Ширина"
            case .giftHeight, .nftHeight: return "Высота"
            case .giftText, .nftText: return "Текст карточки"
            case .giftButton, .nftButton: return "Кнопка «Посмотреть»"
            case .giftPadding, .nftPadding: return "Отступы внутри"
            case .messageText: return "Текст сообщения"
            case .bubbleSize: return "Размер облачка"
            case .messageSpacing: return "Интервал между сообщениями"
            case .timeSize: return "Время отправки"
            case .reactionSize: return "Реакции"
            case .emojiSize: return "Эмодзи"
            case .serviceSize: return "Системные сообщения"
            case .dateSize: return "Даты"
            case .inputSize: return "Поле ввода"
            case .micSize: return "Микрофон"
            case .giftIconSize: return "Подарок"
            case .attachmentSize: return "Вложения"
            case .stickerSize: return "Стикеры"
            case .inputSpacing: return "Интервал между кнопками"
            case .panelHeight: return "Высота панели"
            case .panelGlass: return "Интенсивность Liquid Glass"
            }
        }

        public var range: ClosedRange<Int> {
            switch self {
            case .appScale, .chatListScale, .profileScale, .settingsScale, .chatScale, .textScale: return 80 ... 150
            case .headerWeight, .messageWeight: return -2 ... 2
            case .headerX, .headerY: return -24 ... 24
            case .headerRadius: return 0 ... 40
            case .giftRadius, .nftRadius: return 0 ... 48
            case .bubbleRadius: return 0 ... 16
            case .headerOpacity, .panelOpacity: return 20 ... 100
            case .headerBlur, .panelGlass: return 0 ... 100
            case .headerSpacing, .inputSpacing: return 50 ... 160
            case .messageSpacing: return 50 ... 220
            case .giftText, .giftButton, .giftSize, .giftWidth, .nftText, .nftButton, .nftSize, .nftWidth: return 80 ... 140
            case .giftHeight, .giftModel, .nftHeight, .nftModel: return 65 ... 160
            case .giftPadding, .nftPadding: return 40 ... 170
            case .messageText, .emojiSize: return 75 ... 150
            default: return 80 ... 130
            }
        }

        public var standard: Int {
            return self.range.contains(100) ? 100 : 0
        }

        public func display(_ number: Int) -> String {
            switch self {
            case .headerWeight, .messageWeight: return ["Тонкий", "Лёгкий", "Авто", "Средний", "Жирный"][max(-2, min(2, number)) + 2]
            case .headerRadius, .giftRadius, .nftRadius, .bubbleRadius:
                return number == 0 ? "Авто" : "\(number) pt"
            case .headerX, .headerY: return "\(number) pt"
            default: return "\(number)%"
            }
        }
    }

    public struct Snapshot: Equatable {
        private var values: [Key: Int] = [:]

        public init() {}

        public init(_ values: [Key: Int]) {
            for (key, value) in values {
                self.set(value, for: key)
            }
        }

        public mutating func set(_ value: Int, for key: Key) {
            let range = key.range
            let bounded = min(range.upperBound, max(range.lowerBound, value))
            self.values[key] = bounded == key.standard ? nil : bounded
        }

        public func number(_ key: Key) -> Int {
            return self.values[key] ?? key.standard
        }

        public func value(_ key: Key) -> CGFloat {
            return CGFloat(self.number(key))
        }

        public func factor(_ key: Key) -> CGFloat {
            return self.value(key) / 100.0
        }

        public var textScale: CGFloat {
            return self.factor(.textScale)
        }

        public func scale(_ area: Area) -> CGFloat {
            let key: Key
            switch area {
            case .chatList: key = .chatListScale
            case .profile: key = .profileScale
            case .settings: key = .settingsScale
            case .chat: key = .chatScale
            }
            return min(1.5, max(0.8, self.factor(.appScale) * self.factor(key)))
        }

        /// Unspecified keys always mean native defaults, including after upgrades.
        public func encoded() throws -> Data {
            var raw = [String: Int]()
            for (key, value) in self.values { raw[key.rawValue] = value }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            return try encoder.encode(Document(version: 1, settings: raw))
        }

        public init(data: Data) throws {
            guard data.count <= 32768 else { throw PresetError.invalid }
            let document = try JSONDecoder().decode(Document.self, from: data)
            guard document.version == 1 else { throw PresetError.invalid }
            for (name, value) in document.settings {
                guard let key = Key(rawValue: name), key.range.contains(value) else { throw PresetError.invalid }
                self.set(value, for: key)
            }
        }
    }

    private enum PresetError: Error { case invalid }
    private struct Document: Codable {
        let version: Int
        let settings: [String: Int]
    }

    public static let builtins: [(String, Snapshot)] = [
        ("Standard", Snapshot()),
        ("Compact", Snapshot([.appScale: 90, .messageSpacing: 75, .giftPadding: 80, .nftPadding: 85, .headerSpacing: 80, .inputSpacing: 90])),
        ("Large", Snapshot([.appScale: 115, .textScale: 108, .messageSpacing: 120, .giftModel: 110, .nftModel: 110])),
        ("Missed Style", Snapshot([.headerSize: 108, .glassWidth: 116, .glassHeight: 108, .headerOpacity: 90, .nameSize: 108, .headerWeight: 1, .avatarSize: 112, .giftModel: 126, .nftModel: 132, .giftRadius: 26, .nftRadius: 28, .messageSpacing: 116, .bubbleRadius: 19, .panelOpacity: 92, .panelHeight: 106]))
    ]

    public static let changed = Notification.Name("GhostInterface.changed.v1")
    private static let storageKey = "GhostGram.interface.v1"
    private static let lock = NSLock()
    private static var active: Snapshot = {
        guard let data = UserDefaults.standard.data(forKey: storageKey), let saved = try? Snapshot(data: data) else {
            return Snapshot()
        }
        return saved
    }()

    public static var current: Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return active
    }

    /// Only commit settled edits. Async measurement closures may still be reading the old snapshot.
    public static func apply(_ snapshot: Snapshot) {
        guard snapshot != current, let data = try? snapshot.encoded() else { return }
        lock.lock()
        active = snapshot
        lock.unlock()
        UserDefaults.standard.set(data, forKey: storageKey)
        NotificationCenter.default.post(name: changed, object: nil)
    }
}
