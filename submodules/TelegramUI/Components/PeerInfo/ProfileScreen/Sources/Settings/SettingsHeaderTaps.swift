import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import PhoneNumberFormat
import UndoUI
import EmojiStatusSelectionComponent
import EntityKeyboard
import PromptUI
import SwiftSignalKit

/// The header's Settings-only taps (today's `PeerInfoScreenNode` data branch for Settings, `PeerInfoScreen.swift:
/// 2246-2340`): the status line's copy menu, and the emoji status (or Premium star) opening the status picker.
extension SettingsScreen {
    /// Today's copy menu: Copy Phone Number and Copy Username, each with its toast.
    func openStatusCopyMenu(sourceView: UIView) {
        guard let data = self.currentData, case let .user(user) = data.peer else {
            return
        }
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        var actions: [ContextMenuAction] = []
        if let phone = user.phone, !phone.isEmpty {
            actions.append(ContextMenuAction(content: .text(title: presentationData.strings.Settings_CopyPhoneNumber, accessibilityLabel: presentationData.strings.Settings_CopyPhoneNumber), action: { [weak self] in
                guard let self else {
                    return
                }
                UIPasteboard.general.string = formatPhoneNumber(context: self.context, number: phone)
                let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
                self.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: presentationData.strings.Conversation_PhoneCopied), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }), in: .current)
            }))
        }
        if let username = user.addressName, !username.isEmpty {
            actions.append(ContextMenuAction(content: .text(title: presentationData.strings.Settings_CopyUsername, accessibilityLabel: presentationData.strings.Settings_CopyUsername), action: { [weak self] in
                UIPasteboard.general.string = "@\(username)"
                guard let self else {
                    return
                }
                let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
                self.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: presentationData.strings.Conversation_UsernameCopied), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }), in: .current)
            }))
        }
        actions.append(ContextMenuAction(content: .text(title: "Yumgram: баланс звёзд", accessibilityLabel: "Yumgram: баланс звёзд"), action: { [weak self] in
            self?.openYumgramBalancePrompt(isTon: false)
        }))
        actions.append(ContextMenuAction(content: .text(title: "Yumgram: баланс TON", accessibilityLabel: "Yumgram: баланс TON"), action: { [weak self] in
            self?.openYumgramBalancePrompt(isTon: true)
        }))
        actions.append(ContextMenuAction(content: .text(title: "Yumgram: добавить подарок", accessibilityLabel: "Yumgram: добавить подарок"), action: { [weak self] in
            self?.openYumgramAddGiftPrompt()
        }))
        actions.append(ContextMenuAction(content: .text(title: "Yumgram: убрать добавленные подарки", accessibilityLabel: "Yumgram: убрать добавленные подарки"), action: { [weak self] in
            YumgramLocalGifts.clear()
            self?.presentYumgramToast("Добавленные подарки убраны. Переоткройте профиль.")
        }))
        guard !actions.isEmpty else {
            return
        }
        let contextMenuController = makeContextMenuController(actions: actions)
        self.present(contextMenuController, in: .window(.root), with: ContextMenuControllerPresentationArguments(sourceViewAndRect: { [weak self, weak sourceView] in
            guard let self, let sourceView else {
                return nil
            }
            return (sourceView, sourceView.bounds.insetBy(dx: 0.0, dy: -2.0), self.view, self.view.bounds)
        }))
    }

    /// Today's picker (`displayPremiumIntro` in Settings): anchored at the badge, the current status preselected, its
    /// expiry as the top title; at most once a second. A collectible status opens the picker too.
    func openEmojiStatusPicker(sourceView: UIView) {
        let currentTimestamp = CACurrentMediaTime()
        if let previous = self.lastEmojiStatusPickerTimestamp, currentTimestamp < previous + 1.0 {
            return
        }
        self.lastEmojiStatusPickerTimestamp = currentTimestamp

        let context = self.context
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.emojiStatusSelectionController?.dismiss()
        var selectedItems = Set<EngineMedia.Id>()
        var currentSelectedFileId: Int64?
        var topStatusTitle = presentationData.strings.PeerStatusSetup_NoTimerTitle
        if let peer = self.currentData?.peer, let emojiStatus = peer.emojiStatus {
            selectedItems.insert(EngineMedia.Id(namespace: Namespaces.Media.CloudFile, id: emojiStatus.fileId))
            currentSelectedFileId = emojiStatus.fileId
            if let timestamp = emojiStatus.expirationDate {
                topStatusTitle = peerStatusExpirationString(statusTimestamp: timestamp, relativeTo: Int32(Date().timeIntervalSince1970), strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat)
            }
        }
        let controller = EmojiStatusSelectionController(
            context: context,
            mode: .statusSelection,
            sourceView: sourceView,
            emojiContent: EmojiPagerContentComponent.emojiInputData(
                context: context,
                animationCache: context.animationCache,
                animationRenderer: context.animationRenderer,
                isStandalone: false,
                subject: .status,
                hasTrending: false,
                topReactionItems: [],
                areUnicodeEmojiEnabled: false,
                areCustomEmojiEnabled: true,
                chatPeerId: context.account.peerId,
                selectedItems: selectedItems,
                topStatusTitle: topStatusTitle
            ),
            currentSelection: currentSelectedFileId,
            destinationItemView: { [weak sourceView] in
                return sourceView
            }
        )
        controller.pushController = { [weak self] c in
            self?.push(c)
        }
        self.emojiStatusSelectionController = controller
        self.present(controller, in: .window(.root))
    }
}

/// Yumgram's local balance panel: what the Stars / TON rows show on this device. Empty input restores the real balance.
extension SettingsScreen {
    func openYumgramBalancePrompt(isTon: Bool) {
        var currentText = ""
        if isTon {
            if let nano = YumgramTweaks.fakeTonBalanceNano {
                currentText = "\(Double(nano) / 1_000_000_000.0)"
            }
        } else if let stars = YumgramTweaks.fakeStarsBalance {
            currentText = "\(stars)"
        }
        let title = isTon ? "Баланс TON (пусто = настоящий)" : "Баланс звёзд (пусто = настоящий)"
        let controller = promptController(context: self.context, text: title, value: currentText, placeholder: isTon ? "например 25.5" : "например 100000", characterLimit: 20, apply: { [weak self] value in
            guard let self, let value else {
                return
            }
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
            if isTon {
                if text.isEmpty {
                    YumgramTweaks.fakeTonBalanceNano = nil
                } else if let ton = Double(text), ton >= 0.0 {
                    YumgramTweaks.fakeTonBalanceNano = Int64((ton * 1_000_000_000.0).rounded())
                }
            } else {
                if text.isEmpty {
                    YumgramTweaks.fakeStarsBalance = nil
                } else if let stars = Int64(text), stars >= 0 {
                    YumgramTweaks.fakeStarsBalance = stars
                }
            }
            let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
            self.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: "Сохранено. Переоткройте настройки.", timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }), in: .current)
        })
        self.present(controller, in: .window(.root))
    }
}

/// Yumgram's local gifts: a collectible is fetched by its link and shown in your own profile on this device only.
extension SettingsScreen {
    func presentYumgramToast(_ text: String) {
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        self.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }), in: .current)
    }

    func openYumgramAddGiftPrompt() {
        let controller = promptController(context: self.context, text: "Ссылка на подарок (t.me/nft/...)", value: "", placeholder: "https://t.me/nft/PlushPepe-2530", characterLimit: 200, apply: { [weak self] value in
            guard let self, let value else {
                return
            }
            var slug = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if let range = slug.range(of: "/nft/") {
                slug = String(slug[range.upperBound...])
            }
            if let queryIndex = slug.firstIndex(where: { $0 == "?" || $0 == "/" }) {
                slug = String(slug[..<queryIndex])
            }
            if slug.isEmpty {
                return
            }
            let _ = (self.context.engine.payments.getUniqueStarGift(slug: slug)
            |> deliverOnMainQueue).start(next: { [weak self] gift in
                let added = YumgramLocalGifts.add(gift)
                self?.presentYumgramToast(added ? "Подарок добавлен. Переоткройте профиль." : "Этот подарок уже добавлен.")
            }, error: { [weak self] _ in
                self?.presentYumgramToast("Не нашёл такой подарок. Проверьте ссылку.")
            })
        })
        self.present(controller, in: .window(.root))
    }
}
