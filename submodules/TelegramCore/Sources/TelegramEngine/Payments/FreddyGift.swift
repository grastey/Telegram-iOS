import Foundation
import Postbox
import SwiftSignalKit

public enum FreddyGift {
    // Private local IDs, deliberately outside Telegram's catalog.
    public static let id: Int64 = -7102920260060
    public static let resourceId: Int64 = LocalCommandGift.freddy.resourceId
    public static let displayStars: Int64 = 43

    public static func isPersonalChat(_ peerId: EnginePeer.Id) -> Bool {
        return peerId.namespace == Namespaces.Peer.CloudUser
    }

    public static func isFile(_ file: TelegramMediaFile) -> Bool {
        return file.fileId.namespace == Namespaces.Media.LocalFile && LocalCommandGift.all.contains(where: { $0.id == file.fileId.id })
    }

    public static func isStandardFile(_ file: TelegramMediaFile) -> Bool {
        return isFile(file) && LocalCommandGift.all.contains(where: { $0.id == file.fileId.id && $0.isStandard })
    }

    /// Entity offsets use UTF-16, including the command and any leading whitespace.
    public static func captionEntities(commandText: String, entities: [MessageTextEntity]) -> [MessageTextEntity] {
        guard let range = FreddyCommand.captionRange(in: commandText) else { return [] }
        return entities.compactMap { entity in
            let lower = max(entity.range.lowerBound, range.location)
            let upper = min(entity.range.upperBound, NSMaxRange(range))
            guard lower < upper else { return nil }
            return MessageTextEntity(range: (lower - range.location) ..< (upper - range.location), type: entity.type)
        }
    }

    /// Unknown IDs remain ordinary numbers. Existing entities keep their UTF-16 ranges.
    public static func resolveCaption(account: Account, text: String, entities: [MessageTextEntity]) -> Signal<(String, [MessageTextEntity]), NoError> {
        let protectedRanges = entities.compactMap { entity -> Range<Int>? in
            switch entity.type {
            case .CustomEmoji, .Code, .Pre:
                return entity.range
            default:
                return nil
            }
        }
        let tokens = FreddyCommand.captionEmojiTokens(text).filter { token in
            !protectedRanges.contains(where: { $0.overlaps(token.range) })
        }
        guard !tokens.isEmpty else { return .single((text, entities)) }
        let ids = Array(Set(tokens.map { $0.fileId }))
        return _internal_resolveInlineStickers(postbox: account.postbox, network: account.network, fileIds: ids)
        |> map { files -> (String, [MessageTextEntity]) in
            var resolvedEmoji: [Int64: String] = [:]
            for (fileId, file) in files {
                for attribute in file.attributes {
                    if case let .CustomEmoji(_, _, alt, _) = attribute, !alt.isEmpty {
                        resolvedEmoji[fileId] = alt
                        break
                    }
                }
            }
            let replacementRanges = tokens.filter { resolvedEmoji[$0.fileId] != nil }.map { $0.range }
            let captionEntities = entities.filter { entity in
                switch entity.type {
                case .PhoneNumber, .BankCard, .Url, .TextUrl:
                    return !replacementRanges.contains(where: { $0.overlaps(entity.range) })
                default:
                    return true
                }
            }
            let result = FreddyCommand.replacingCaptionEmoji(text: text, entityRanges: captionEntities.map { $0.range },
                resolvedEmoji: resolvedEmoji, protectedRanges: protectedRanges)
            var resultEntities = zip(captionEntities, result.entityRanges).compactMap { entity, range -> MessageTextEntity? in
                guard !range.isEmpty else { return nil }
                return MessageTextEntity(range: range, type: entity.type)
            }
            resultEntities.append(contentsOf: result.emoji.map { value in
                return MessageTextEntity(range: value.range, type: .CustomEmoji(stickerPack: nil, fileId: value.fileId))
            })
            return (result.text, resultEntities.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }))
        }
    }

    /// Render-only projection: preserves Telegram identity and read state.
    /// The original command stays in Postbox; no message is deleted or sent.
    public static func incomingMessage(_ message: EngineMessage, gift: StarGift, accountPeerId: EnginePeer.Id) -> EngineMessage {
        let raw = message._asMessage()
        guard raw.id.namespace == Namespaces.Message.Cloud, raw.id.peerId != accountPeerId,
              FreddyCommand.shouldReplaceIncoming(text: raw.text, isIncoming: raw.flags.contains(.Incoming),
                isPersonalChat: isPersonalChat(raw.id.peerId), hasMedia: !raw.media.isEmpty,
                isForwarded: raw.forwardInfo != nil, authorMatchesChat: raw.author?.id == raw.id.peerId),
              let command = FreddyCommand.parse(raw.text),
              case let .generic(value) = gift, value.id == command.gift.id,
              isFile(value.file) else { return message }
        let caption: String? = command.caption.isEmpty ? nil : command.caption
        let originalEntities = raw.attributes.compactMap { ($0 as? TextEntitiesMessageAttribute)?.entities }.flatMap { $0 }
        let entities = captionEntities(commandText: raw.text, entities: originalEntities)
        let action = TelegramMediaAction(action: .starGift(
            gift: gift, convertStars: command.gift.convertStars, text: caption, entities: caption == nil ? nil : entities,
            nameHidden: false, savedToProfile: true, converted: false, upgraded: false,
            canUpgrade: GhostGramLocalGifts.canUpgrade(gift), upgradeStars: nil, isRefunded: false, isPrepaidUpgrade: false,
            upgradeMessageId: nil, peerId: nil, senderId: raw.author?.id, savedId: nil,
            prepaidUpgradeHash: nil, giftMessageId: nil, upgradeSeparate: false,
            isAuctionAcquired: false, toPeerId: accountPeerId, number: nil
        ))
        return EngineMessage(raw.withUpdatedText("").withUpdatedMedia([action]))
    }

    public static func introKind(_ message: EngineMessage) -> String? {
        let raw = message._asMessage()
        guard raw.id.namespace == Namespaces.Message.Cloud, !raw.isCopyProtected(),
              !raw.containsSecretMedia, raw.media.count == 1 else { return nil }
        if raw.media.first is TelegramMediaImage { return "Фото" }
        if let file = raw.media.first as? TelegramMediaFile {
            if file.isSticker || file.isAnimatedSticker || file.isVideoSticker { return "Стикер" }
            if file.isAnimated || file.mimeType == "image/gif" { return "GIF" }
        }
        return nil
    }

    public static func introMessage(peer: EnginePeer, account: EnginePeer, outgoing: Bool, serial: Int32,
                                    text: String, entities: [MessageTextEntity], source: EngineMessage?) -> EngineMessage {
        let author = outgoing ? account : peer
        var peers = SimpleDictionary<PeerId, Peer>()
        peers[peer.id] = peer._asPeer()
        peers[account.id] = account._asPeer()
        let attributes: [MessageAttribute] = entities.isEmpty ? [] : [TextEntitiesMessageAttribute(entities: entities)]
        let message = Message(stableId: UInt32.max - UInt32(serial), stableVersion: 0,
            id: MessageId(peerId: peer.id, namespace: Namespaces.Message.Local, id: Int32.max - serial),
            globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: nil,
            timestamp: Int32(clamping: Int64(Date().timeIntervalSince1970)), flags: outgoing ? [] : [.Incoming],
            tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil,
            author: author._asPeer(), text: text, attributes: attributes, media: source?.media ?? [], peers: peers,
            associatedMessages: SimpleDictionary<MessageId, Message>(), associatedMessageIds: [],
            associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
        return EngineMessage(message)
    }

    public static func studioMessage(author peer: EnginePeer, accountId: EnginePeer.Id, serial: Int32, gift: StarGift, text: String, entities: [MessageTextEntity]) -> EngineMessage {
        let author = peer._asPeer()
        let id = peer.id
        let authorId = id
        let caption: String? = text.isEmpty ? nil : text
        let captionEntities: [MessageTextEntity]? = caption == nil ? nil : entities
        let actionType: TelegramMediaActionType
        switch gift {
        case let .generic(genericGift):
            actionType = .starGift(
                gift: gift, convertStars: genericGift.convertStars,
                text: caption,
                entities: captionEntities, nameHidden: false, savedToProfile: true, converted: false,
                upgraded: false, canUpgrade: false, upgradeStars: nil, isRefunded: false,
                isPrepaidUpgrade: false, upgradeMessageId: nil, peerId: nil,
                senderId: authorId, savedId: nil, prepaidUpgradeHash: nil,
                giftMessageId: nil, upgradeSeparate: false, isAuctionAcquired: false,
                toPeerId: accountId, number: nil
            )
        case .unique:
            actionType = .starGiftUnique(
                gift: gift, isUpgrade: false, isTransferred: true, savedToProfile: false,
                canExportDate: nil, transferStars: nil, isRefunded: false,
                isPrepaidUpgrade: false, peerId: nil, senderId: authorId,
                savedId: nil, resaleAmount: nil, canTransferDate: nil, canResaleDate: nil,
                dropOriginalDetailsStars: nil, assigned: false, fromOffer: false,
                canCraftAt: nil, isCrafted: false, text: caption, entities: captionEntities, nameHidden: false
            )
        }
        let action = TelegramMediaAction(action: actionType)
        var peers = SimpleDictionary<PeerId, Peer>()
        peers[id] = author
        let message = Message(stableId: UInt32.max - UInt32(serial), stableVersion: 0,
            id: MessageId(peerId: id, namespace: Namespaces.Message.Local, id: Int32.max - serial),
            globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: nil,
            timestamp: Int32(clamping: Int64(Date().timeIntervalSince1970)), flags: [.Incoming],
            tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil,
            author: author, text: text, attributes: [], media: [action], peers: peers,
            associatedMessages: SimpleDictionary<MessageId, Message>(), associatedMessageIds: [],
            associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
        return EngineMessage(message)
    }

    public static func make(account: Account, data: Data, definition: LocalCommandGift = .freddy) -> StarGift {
        GhostGramLocalGifts.rememberResource(account: account, resourceId: definition.resourceId, data: data)
        let resource = LocalFileMediaResource(fileId: definition.resourceId)
        account.postbox.mediaBox.storeResourceData(resource.id, data: data, synchronous: true)
        let file = TelegramMediaFile(
            fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: definition.id), partialReference: nil,
            resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil,
            mimeType: definition.mimeType, size: Int64(data.count),
            attributes: [.FileName(fileName: definition.resourceName + "." + definition.resourceExtension), .Animated,
                         .ImageSize(size: PixelDimensions(width: 512, height: 512)),
                         .Sticker(displayText: "🎁", packReference: nil, maskData: nil)],
            alternativeRepresentations: []
        )
        return .generic(StarGift.Gift(
            id: definition.id, title: definition.title, file: file, price: definition.stars, convertStars: definition.convertStars,
            availability: nil, soldOut: nil, flags: [], upgradeStars: nil, releasedBy: nil,
            perUserLimit: nil, lockedUntilDate: nil, auctionSlug: nil, auctionGiftsPerRound: nil,
            auctionStartDate: nil, upgradeVariantsCount: nil, background: nil
        ))
    }
}
