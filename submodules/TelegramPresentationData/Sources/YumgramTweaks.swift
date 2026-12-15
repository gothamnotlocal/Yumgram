import Foundation
import TelegramCore

/// Local, cosmetic-only overrides for this build. Nothing here touches the server:
/// the real balance is unchanged, only what is drawn on screen.
public enum YumgramTweaks {
    private static let starsKey = "yumgram.fakeStarsBalance"
    private static let tonKey = "yumgram.fakeTonBalanceNano"

    /// Stars balance to display, in whole stars. `nil` shows the real balance.
    public static var fakeStarsBalance: Int64? {
        get {
            return YumgramTweaks.read(YumgramTweaks.starsKey)
        }
        set {
            YumgramTweaks.write(YumgramTweaks.starsKey, newValue)
        }
    }

    /// TON balance to display, in nanoTON (1 TON = 1_000_000_000). `nil` shows the real balance.
    public static var fakeTonBalanceNano: Int64? {
        get {
            return YumgramTweaks.read(YumgramTweaks.tonKey)
        }
        set {
            YumgramTweaks.write(YumgramTweaks.tonKey, newValue)
        }
    }

    private static func read(_ key: String) -> Int64? {
        guard let number = UserDefaults.standard.object(forKey: key) as? NSNumber else {
            return nil
        }
        return number.int64Value
    }

    private static func write(_ key: String, _ value: Int64?) {
        if let value {
            UserDefaults.standard.set(NSNumber(value: value), forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    public static func displayedStars(_ real: StarsAmount) -> StarsAmount {
        if let value = YumgramTweaks.fakeStarsBalance {
            return StarsAmount(value: value, nanos: 0)
        }
        return real
    }

    public static func displayedTon(_ real: Int64) -> Int64 {
        if let value = YumgramTweaks.fakeTonBalanceNano {
            return value
        }
        return real
    }

    /// For views that show either currency through one `StarsAmount`.
    public static func displayed(_ real: StarsAmount, isTon: Bool) -> StarsAmount {
        if isTon {
            if let value = YumgramTweaks.fakeTonBalanceNano {
                return StarsAmount(value: value, nanos: 0)
            }
            return real
        }
        return YumgramTweaks.displayedStars(real)
    }

    /// A whole account state with the shown balance swapped in (settings rows read it).
    public static func displayedState(_ state: StarsContext.State?, isTon: Bool) -> StarsContext.State? {
        guard var state else {
            return nil
        }
        state.balance = YumgramTweaks.displayed(state.balance, isTon: isTon)
        return state
    }
}
