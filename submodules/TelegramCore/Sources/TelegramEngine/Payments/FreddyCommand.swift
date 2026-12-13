import Foundation

/// Private chat-only artwork, deliberately separate from the Telegram gift catalog.
public struct LocalCommandGift: Equatable {
    public let id: Int64
    public let title: String
    public let aliases: [String]
    public let resourceName: String
    public let resourceExtension: String
    public let stars: Int64

    public init(id: Int64, title: String, aliases: [String], resourceName: String, resourceExtension: String, stars: Int64) {
        self.id = id
        self.title = title
        self.aliases = aliases
        self.resourceName = resourceName
        self.resourceExtension = resourceExtension
        self.stars = stars
    }

    public var isStandard: Bool { return self.resourceName.hasPrefix("ChatGiftRegular") }
    public var convertStars: Int64 {
        guard self.isStandard else { return self.stars }
        switch self.stars {
        case 15: return 13
        case 25: return 21
        case 50: return 42
        case 100: return 85
        default: return self.stars
        }
    }

    public var resourceId: Int64 { return self.id - 1 }
    public var mimeType: String { return self.resourceExtension == "tgs" ? "application/x-tgsticker" : "video/webm" }

    public static let freddy = LocalCommandGift(id: -7102920260060, title: "Freddy · Halloween", aliases: ["/freddy", "/halloween", "/фреди", "/фредди"], resourceName: "FreddyHalloween60", resourceExtension: "webm", stars: 43)
    public static let newYearBear = LocalCommandGift(id: -7102920260310, title: "Новогодний мишка", aliases: ["/нгмишка"], resourceName: "ChatGiftGrinchBear", resourceExtension: "tgs", stars: 50)
    public static let all: [LocalCommandGift] = [
        newYearBear,
        freddy,
        LocalCommandGift(id: -7102920260100, title: "Кибертрак", aliases: ["/кибертрак", "/cybertruck"], resourceName: "ChatGiftCybertruck", resourceExtension: "tgs", stars: 5000),
        LocalCommandGift(id: -7102920260110, title: "Молоток", aliases: ["/молоток", "/hammer"], resourceName: "ChatGiftHammer", resourceExtension: "tgs", stars: 500),
        LocalCommandGift(id: -7102920260120, title: "Золотой крест", aliases: ["/крест", "/cross"], resourceName: "ChatGiftCross", resourceExtension: "tgs", stars: 2500),
        LocalCommandGift(id: -7102920260130, title: "Снеговик", aliases: ["/снеговик", "/snowman"], resourceName: "ChatGiftSnowman", resourceExtension: "tgs", stars: 1000),
        LocalCommandGift(id: -7102920260140, title: "Пряник", aliases: ["/пряник", "/gingerbread"], resourceName: "ChatGiftGingerbread", resourceExtension: "tgs", stars: 500),
        LocalCommandGift(id: -7102920260150, title: "Тедди", aliases: ["/тедди", "/teddy"], resourceName: "ChatGiftTeddy", resourceExtension: "tgs", stars: 2500),
        LocalCommandGift(id: -7102920260160, title: "Какао", aliases: ["/какао", "/cocoa"], resourceName: "ChatGiftCocoa", resourceExtension: "tgs", stars: 100),
        LocalCommandGift(id: -7102920260170, title: "Звёздочка", aliases: ["/звезда", "/star"], resourceName: "ChatGiftStar", resourceExtension: "tgs", stars: 1000),
        LocalCommandGift(id: -7102920260180, title: "Молоко с печеньем", aliases: ["/печенье", "/cookie"], resourceName: "ChatGiftCookie", resourceExtension: "tgs", stars: 100),
        LocalCommandGift(id: -7102920260200, title: "Мишка", aliases: ["/мишка"], resourceName: "ChatGiftRegularBear", resourceExtension: "tgs", stars: 15),
        LocalCommandGift(id: -7102920260210, title: "Сердце", aliases: ["/сердце"], resourceName: "ChatGiftRegularHeart", resourceExtension: "tgs", stars: 15),
        LocalCommandGift(id: -7102920260220, title: "Подарок", aliases: ["/подарок"], resourceName: "ChatGiftRegularBox", resourceExtension: "tgs", stars: 25),
        LocalCommandGift(id: -7102920260230, title: "Роза", aliases: ["/роза"], resourceName: "ChatGiftRegularRose", resourceExtension: "tgs", stars: 25),
        LocalCommandGift(id: -7102920260240, title: "Торт", aliases: ["/торт"], resourceName: "ChatGiftRegularCake", resourceExtension: "tgs", stars: 50),
        LocalCommandGift(id: -7102920260250, title: "Букет", aliases: ["/букет"], resourceName: "ChatGiftRegularBouquet", resourceExtension: "tgs", stars: 50),
        LocalCommandGift(id: -7102920260260, title: "Ракета", aliases: ["/ракета"], resourceName: "ChatGiftRegularRocket", resourceExtension: "tgs", stars: 50),
        LocalCommandGift(id: -7102920260270, title: "Шампанское", aliases: ["/шампанское"], resourceName: "ChatGiftRegularChampagne", resourceExtension: "tgs", stars: 50),
        LocalCommandGift(id: -7102920260280, title: "Кубок", aliases: ["/кубок"], resourceName: "ChatGiftRegularTrophy", resourceExtension: "tgs", stars: 100),
        LocalCommandGift(id: -7102920260290, title: "Кольцо", aliases: ["/кольцо"], resourceName: "ChatGiftRegularRing", resourceExtension: "tgs", stars: 100),
        LocalCommandGift(id: -7102920260300, title: "Алмаз", aliases: ["/алмаз"], resourceName: "ChatGiftRegularGem", resourceExtension: "tgs", stars: 100)
    ]
}

/// Animation commands displayed locally; no catalog purchase or Stars transaction.
public struct FreddyCommand: Equatable {
    public let caption: String
    public let gift: LocalCommandGift

    public static func parse(_ text: String) -> FreddyCommand? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
        guard let first = parts.first,
              let gift = LocalCommandGift.all.first(where: { $0.aliases.contains(first.lowercased()) }) else { return nil }
        let caption = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return FreddyCommand(caption: String(caption.prefix(1024)), gift: gift)
    }
    /// Whitespace-delimited decimal IDs are resolved by Telegram before replacement.
    public static func captionEmojiTokens(_ text: String) -> [(range: Range<Int>, fileId: Int64)] {
        guard let expression = try? NSRegularExpression(pattern: "(?<!\\S)[0-9]+(?!\\S)") else { return [] }
        return expression.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).compactMap { match in
            guard let fileId = Int64((text as NSString).substring(with: match.range)), fileId > 0 else { return nil }
            return (match.range.location ..< NSMaxRange(match.range), fileId)
        }
    }

    public static func captionRange(in text: String) -> NSRange? {
        guard let command = parse(text), !command.caption.isEmpty,
              let start = text.firstIndex(where: { !$0.isWhitespace }) else { return nil }
        let commandEnd = text[start...].firstIndex(where: { $0.isWhitespace }) ?? text.endIndex
        let offset = text[..<commandEnd].utf16.count
        let source = text as NSString
        let range = source.range(of: command.caption, options: [], range: NSRange(location: offset, length: source.length - offset))
        return range.location == NSNotFound ? nil : range
    }

    public static func replacingCaptionEmoji(text: String, entityRanges: [Range<Int>], resolvedEmoji: [Int64: String], protectedRanges: [Range<Int>]? = nil) -> (text: String, entityRanges: [Range<Int>], emoji: [(range: Range<Int>, fileId: Int64)]) {
        let tokens = captionEmojiTokens(text).filter { token in
            !(protectedRanges ?? entityRanges).contains(where: { $0.overlaps(token.range) })
        }
        let result = NSMutableString(string: text)
        var ranges = entityRanges
        var emoji: [(range: Range<Int>, fileId: Int64)] = []
        for token in tokens.reversed() {
            guard let alt = resolvedEmoji[token.fileId], !alt.isEmpty else { continue }
            let length = (alt as NSString).length
            let delta = length - token.range.count
            result.replaceCharacters(in: NSRange(location: token.range.lowerBound, length: token.range.count), with: alt)
            ranges = ranges.map { range in
                let lower: Int
                let upper: Int
                if range.lowerBound >= token.range.upperBound {
                    lower = range.lowerBound + delta
                } else if range.lowerBound > token.range.lowerBound {
                    lower = token.range.lowerBound
                } else {
                    lower = range.lowerBound
                }
                if range.upperBound >= token.range.upperBound {
                    upper = range.upperBound + delta
                } else if range.upperBound > token.range.lowerBound {
                    upper = token.range.lowerBound + length
                } else {
                    upper = range.upperBound
                }
                return lower ..< max(lower, upper)
            }
            emoji = emoji.map { value in
                return ((value.range.lowerBound + delta) ..< (value.range.upperBound + delta), value.fileId)
            }
            emoji.append((token.range.lowerBound ..< (token.range.lowerBound + length), token.fileId))
        }
        return (result as String, ranges, emoji.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }))
    }

    public static func shouldReplaceIncoming(text: String, isIncoming: Bool, isPersonalChat: Bool, hasMedia: Bool, isForwarded: Bool, authorMatchesChat: Bool) -> Bool {
        return isIncoming && isPersonalChat && !hasMedia && !isForwarded && authorMatchesChat && parse(text) != nil
    }
}
