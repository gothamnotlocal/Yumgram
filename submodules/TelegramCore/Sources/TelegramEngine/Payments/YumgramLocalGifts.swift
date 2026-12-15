import Foundation
import Postbox

/// Yumgram: collectible gifts shown in the user's own profile on this device only. Nothing is sent to the server:
/// other people never see them, and they cannot be sold, transferred or crafted for real.
public enum YumgramLocalGifts {
    private static let key = "yumgram.localGifts"

    public static func load() -> [ProfileGiftsContext.State.StarGift] {
        guard let data = UserDefaults.standard.data(forKey: YumgramLocalGifts.key) else {
            return []
        }
        guard let gifts = try? JSONDecoder().decode([ProfileGiftsContext.State.StarGift].self, from: data) else {
            return []
        }
        return gifts
    }

    private static func save(_ gifts: [ProfileGiftsContext.State.StarGift]) {
        if gifts.isEmpty {
            UserDefaults.standard.removeObject(forKey: YumgramLocalGifts.key)
        } else if let data = try? JSONEncoder().encode(gifts) {
            UserDefaults.standard.set(data, forKey: YumgramLocalGifts.key)
        }
    }

    /// Adds a collectible (fetched from the server by its link) to the local list. Returns false if it is already there.
    @discardableResult
    public static func add(_ uniqueGift: StarGift.UniqueGift) -> Bool {
        var gifts = YumgramLocalGifts.load()
        let gift = StarGift.unique(uniqueGift)
        if gifts.contains(where: { $0.gift == gift }) {
            return false
        }
        gifts.insert(ProfileGiftsContext.State.StarGift(
            gift: gift,
            reference: nil,
            fromPeer: nil,
            date: Int32(Date().timeIntervalSince1970),
            text: nil,
            entities: nil,
            nameHidden: true,
            savedToProfile: true,
            pinnedToTop: false,
            convertStars: nil,
            canUpgrade: false,
            canExportDate: nil,
            upgradeStars: nil,
            transferStars: nil,
            canTransferDate: nil,
            canResaleDate: nil,
            collectionIds: nil,
            prepaidUpgradeHash: nil,
            upgradeSeparate: false,
            dropOriginalDetailsStars: nil,
            number: nil,
            isRefunded: false,
            canCraftAt: nil
        ), at: 0)
        YumgramLocalGifts.save(gifts)
        return true
    }

    public static func clear() {
        YumgramLocalGifts.save([])
    }

    /// The real list with the local gifts in front.
    static func apply(to state: ProfileGiftsContext.State) -> ProfileGiftsContext.State {
        let locals = YumgramLocalGifts.load().filter { local in
            return !state.gifts.contains(where: { $0.gift == local.gift })
        }
        if locals.isEmpty {
            return state
        }
        var state = state
        state.gifts = locals + state.gifts
        state.filteredGifts = locals + state.filteredGifts
        if let count = state.count {
            state.count = count + Int32(locals.count)
        }
        return state
    }
}
