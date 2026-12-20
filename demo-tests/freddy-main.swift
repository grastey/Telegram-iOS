import Foundation

func check(_ condition: @autoclosure () -> Bool) {
    precondition(condition())
}
check(FreddyCommand.parse("/freddy")?.caption == "")
check(FreddyCommand.parse(" /FREDDY  Happy Halloween 🎃 ")?.caption == "Happy Halloween 🎃")
check(FreddyCommand.parse("/halloween Привет")?.caption == "Привет")
for ordinary in ["hello", "/freddy123", "/freddy@somebot", "hello /freddy", ""] {
    check(FreddyCommand.parse(ordinary) == nil)
}
check(FreddyCommand.parse("/freddy " + String(repeating: "a", count: 1100))?.caption.count == 1024)
check(FreddyCommand.parse("/ФРЕДИ")?.caption == "")
check(FreddyCommand.parse("/фредди Привет")?.caption == "Привет")
for command in ["/freddy", "/halloween", "/фреди", "/фредди Привет"] {
    check(FreddyCommand.shouldReplaceIncoming(text: command, isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: false, authorMatchesChat: true))
}
check(!FreddyCommand.shouldReplaceIncoming(text: "/freddy", isIncoming: false, isPersonalChat: true, hasMedia: false, isForwarded: false, authorMatchesChat: true))
check(!FreddyCommand.shouldReplaceIncoming(text: "/freddy", isIncoming: true, isPersonalChat: false, hasMedia: false, isForwarded: false, authorMatchesChat: true))
check(!FreddyCommand.shouldReplaceIncoming(text: "/freddy", isIncoming: true, isPersonalChat: true, hasMedia: true, isForwarded: false, authorMatchesChat: true))
check(!FreddyCommand.shouldReplaceIncoming(text: "/freddy", isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: true, authorMatchesChat: true))
check(!FreddyCommand.shouldReplaceIncoming(text: "/freddy", isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: false, authorMatchesChat: false))
check(!FreddyCommand.shouldReplaceIncoming(text: "hello /freddy", isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: false, authorMatchesChat: true))
print("Freddy command tests passed")

// Every alias selects its own artwork and fixed price; the entire remaining text is the caption.
check(LocalCommandGift.all.count == 22)
let allIds = LocalCommandGift.all.map { $0.id }
check(Set(allIds).count == allIds.count)
let allResourceIds = LocalCommandGift.all.map { $0.resourceId }
check(Set(allResourceIds).count == allResourceIds.count)
check(Set(allIds).isDisjoint(with: Set(allResourceIds)))
let allAliases = LocalCommandGift.all.flatMap { $0.aliases }
check(Set(allAliases).count == allAliases.count)
for gift in LocalCommandGift.all {
    for alias in gift.aliases {
        check(FreddyCommand.parse(alias)?.gift == gift)
        check(FreddyCommand.parse(" \n" + alias.uppercased() + "\t С днём рождения! 🎁\nОт друга ")?.caption == "С днём рождения! 🎁\nОт друга")
        check(FreddyCommand.parse(alias + "\n  ")?.caption == "")
        check(FreddyCommand.parse(alias + "123") == nil)
        check(FreddyCommand.parse(alias + "@somebot") == nil)
        check(FreddyCommand.shouldReplaceIncoming(text: alias, isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: false, authorMatchesChat: true))
        check(!FreddyCommand.shouldReplaceIncoming(text: alias, isIncoming: true, isPersonalChat: false, hasMedia: false, isForwarded: false, authorMatchesChat: true))
        check(!FreddyCommand.shouldReplaceIncoming(text: alias, isIncoming: true, isPersonalChat: true, hasMedia: true, isForwarded: false, authorMatchesChat: true))
        check(!FreddyCommand.shouldReplaceIncoming(text: alias, isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: true, authorMatchesChat: true))
        check(!FreddyCommand.shouldReplaceIncoming(text: alias, isIncoming: true, isPersonalChat: true, hasMedia: false, isForwarded: false, authorMatchesChat: false))
    }
    if gift.id != LocalCommandGift.freddy.id {
        check([15, 25, 50, 100, 500, 1000, 2500, 5000].contains(gift.stars))
        check(gift.resourceExtension == "tgs")
        check(gift.mimeType == "application/x-tgsticker")
    }
}
check(FreddyCommand.parse("/тедди Люблю тебя ❤️")?.caption == "Люблю тебя ❤️")
check(FreddyCommand.parse("/тедди")?.gift.resourceName == "ChatGiftTeddy")
check(FreddyCommand.parse("/тедди /звезда это комментарий")?.caption == "/звезда это комментарий")
check(FreddyCommand.parse("/тедди " + String(repeating: "👨‍👩‍👧‍👦", count: 1050))?.caption.count == 1024)
check(FreddyCommand.parse("/unknown") == nil)
check(FreddyCommand.parse("/мишка привет")?.caption == "привет")
check(FreddyCommand.parse("/мишка")?.gift.resourceName == "ChatGiftRegularBear")
print("All 22 local gifts, aliases, captions, IDs and incoming eligibility passed")


// Standard purchase prices and conversion values are separate.
let standardPrices: [String: Int64] = ["/мишка": 15, "/сердце": 15, "/подарок": 25, "/роза": 25, "/торт": 50, "/букет": 50, "/ракета": 50, "/шампанское": 50, "/кубок": 100, "/кольцо": 100, "/алмаз": 100]
for (alias, price) in standardPrices {
    let gift = FreddyCommand.parse(alias)!.gift
    check(gift.isStandard)
    check(gift.stars == price)
    check(gift.convertStars == [15: Int64(13), 25: 21, 50: 42, 100: 85][price])
}
for (alias, expected) in ["/нгмишка": Int64(43), "/какао": 85, "/печенье": 85,
                          "/тедди": 2125, "/снеговик": 850, "/пряник": 425, "/звезда": 850] {
    let gift = FreddyCommand.parse(alias)!.gift
    check(gift.isStandard && gift.convertStars == expected)
}
check(LocalCommandGift.newYearBear.stars == 50)
check(!LocalCommandGift.freddy.isStandard)
check(FreddyCommand.studioNFTSlug("https://t.me/nft/PlushPepe-123/?ref=x") == "PlushPepe-123")
check(FreddyCommand.studioNFTSlug("nft:PlushPepe-123") == "PlushPepe-123")
for bad in ["https://t.me.example/nft/Pepe-1", "https://t.me/nft/Pepe-1/x", "nft:NoNumber", "nft:Pepe-0"] {
    check(FreddyCommand.studioNFTSlug(bad) == nil)
}
let caption = "привет ❤️ 394298432 123"
let tokens = FreddyCommand.captionEmojiTokens(caption)
check(tokens.map { $0.fileId } == [394298432, 123])
for token in tokens {
    check(Int64((caption as NSString).substring(with: NSRange(location: token.range.lowerBound, length: token.range.count))) == token.fileId)
}
check(FreddyCommand.captionEmojiTokens("0 -1 99999999999999999999999 abc123 12abc").isEmpty)
check(FreddyCommand.captionEmojiTokens("394298432\n394298432").count == 2)
print("Standard prices, conversion values and emoji token UTF-16 ranges passed")

let commandText = " \n /мишка  привет ❤️ 394298432   "
let originalCaptionRange = FreddyCommand.captionRange(in: commandText)!
check((commandText as NSString).substring(with: originalCaptionRange) == "привет ❤️ 394298432")
check(FreddyCommand.captionRange(in: "/мишка") == nil)
let rawCaption = "❤️ 111 привет 222 конец"
let endRange = (rawCaption as NSString).range(of: "конец")
let replacement = FreddyCommand.replacingCaptionEmoji(text: rawCaption, entityRanges: [endRange.location ..< NSMaxRange(endRange)], resolvedEmoji: [111: "🎉", 222: "👨‍👩‍👧‍👦"])
check(replacement.text == "❤️ 🎉 привет 👨‍👩‍👧‍👦 конец")
check(replacement.emoji.map { $0.fileId } == [111, 222])
for emoji in replacement.emoji {
    let rendered = (replacement.text as NSString).substring(with: NSRange(location: emoji.range.lowerBound, length: emoji.range.count))
    check(rendered == (emoji.fileId == 111 ? "🎉" : "👨‍👩‍👧‍👦"))
}
check((replacement.text as NSString).substring(with: NSRange(location: replacement.entityRanges[0].lowerBound, length: replacement.entityRanges[0].count)) == "конец")
let protected = FreddyCommand.replacingCaptionEmoji(text: "111 222", entityRanges: [0..<3], resolvedEmoji: [111: "🎉"])
check(protected.text == "111 222")
check(protected.emoji.isEmpty)
let repeated = FreddyCommand.replacingCaptionEmoji(text: "111 111 123", entityRanges: [], resolvedEmoji: [111: "❤️"])
check(repeated.text == "❤️ ❤️ 123")
check(repeated.emoji.count == 2)
print("Caption trimming, multiple animated emoji, unknown IDs, existing entities and UTF-16 offsets passed")

let unresolved = FreddyCommand.replacingCaptionEmoji(text: "привет 394298432", entityRanges: [], resolvedEmoji: [:])
check(unresolved.text == "привет 394298432")
check(unresolved.emoji.isEmpty)

check(FreddyCommand.parse("/нгмишка привет 5267102644886853973")?.caption == "привет 5267102644886853973")
check(FreddyCommand.parse("/НГМИШКА")?.gift == LocalCommandGift.newYearBear)

// Formatting must not prevent a valid numeric ID from becoming an emoji.
let formattedNumber = FreddyCommand.replacingCaptionEmoji(text: "привет 5267102644886853973", entityRanges: [0..<26],
    resolvedEmoji: [5267102644886853973: "🎁"], protectedRanges: [])
check(formattedNumber.text == "привет 🎁")
check(formattedNumber.emoji.count == 1)
check(formattedNumber.entityRanges == [0..<9])
let underlinedNumber = FreddyCommand.replacingCaptionEmoji(text: "111 222", entityRanges: [0..<3, 4..<7],
    resolvedEmoji: [111: "🎁", 222: "❤️"], protectedRanges: [])
check(underlinedNumber.text == "🎁 ❤️")
check(underlinedNumber.entityRanges == [0..<2, 3..<5])
let codeNumber = FreddyCommand.replacingCaptionEmoji(text: "111 222", entityRanges: [0..<3],
    resolvedEmoji: [111: "🎁", 222: "❤️"], protectedRanges: [0..<3])
check(codeNumber.text == "111 ❤️")
print("PASS: formatted numeric emoji IDs, enclosing entities and protected code spans")
