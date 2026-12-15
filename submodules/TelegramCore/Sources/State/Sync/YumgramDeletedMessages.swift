import Foundation
import Postbox

/// Yumgram: messages other people delete on the server stay in the local history, marked with a note.
/// Only incoming messages of cloud chats are kept; service messages, disappearing messages and secret chats
/// are deleted as before. Turn off with `UserDefaults` key `yumgram.keepDeletedMessages` = false.
enum YumgramDeletedMessages {
    static let marker = "\n\u{1F5D1} удалено"

    static var isEnabled: Bool {
        return (UserDefaults.standard.object(forKey: "yumgram.keepDeletedMessages") as? Bool) ?? true
    }

    /// Marks the messages that are kept and returns the ids that must still be deleted.
    static func keepIncoming(transaction: Transaction, ids: [MessageId]) -> [MessageId] {
        if !YumgramDeletedMessages.isEnabled {
            return ids
        }
        var remaining: [MessageId] = []
        for id in ids {
            if !YumgramDeletedMessages.markIfKept(transaction: transaction, id: id) {
                remaining.append(id)
            }
        }
        return remaining
    }

    /// The same for the global ids of private chats and basic groups: ids whose messages are all kept are dropped.
    static func keepIncoming(transaction: Transaction, globalIds: [Int32]) -> [Int32] {
        if !YumgramDeletedMessages.isEnabled {
            return globalIds
        }
        var remaining: [Int32] = []
        for globalId in globalIds {
            let messageIds = transaction.messageIdsForGlobalIds([globalId])
            if messageIds.isEmpty {
                remaining.append(globalId)
                continue
            }
            var allKept = true
            for messageId in messageIds {
                if !YumgramDeletedMessages.markIfKept(transaction: transaction, id: messageId) {
                    allKept = false
                }
            }
            if !allKept {
                remaining.append(globalId)
            }
        }
        return remaining
    }

    private static func markIfKept(transaction: Transaction, id: MessageId) -> Bool {
        guard id.namespace == Namespaces.Message.Cloud, id.peerId.namespace != Namespaces.Peer.SecretChat else {
            return false
        }
        guard let message = transaction.getMessage(id), message.flags.contains(.Incoming) else {
            return false
        }
        for media in message.media {
            if media is TelegramMediaAction {
                return false
            }
        }
        for attribute in message.attributes {
            if attribute is AutoremoveTimeoutMessageAttribute || attribute is AutoclearTimeoutMessageAttribute {
                return false
            }
        }
        if message.text.hasSuffix(YumgramDeletedMessages.marker) {
            return true
        }
        transaction.updateMessage(id, update: { currentMessage in
            var storeForwardInfo: StoreMessageForwardInfo?
            if let forwardInfo = currentMessage.forwardInfo {
                storeForwardInfo = StoreMessageForwardInfo(authorId: forwardInfo.author?.id, sourceId: forwardInfo.source?.id, sourceMessageId: forwardInfo.sourceMessageId, date: forwardInfo.date, authorSignature: forwardInfo.authorSignature, psaType: forwardInfo.psaType, flags: forwardInfo.flags)
            }
            return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: storeForwardInfo, authorId: currentMessage.author?.id, text: currentMessage.text + YumgramDeletedMessages.marker, attributes: currentMessage.attributes, media: currentMessage.media))
        })
        return true
    }
}
