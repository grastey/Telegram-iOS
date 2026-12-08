import Foundation

public enum GhostGramSnowSettings {
    public static let changed = Notification.Name("GhostGram.snow.changed")
    public static func intensity(accountId: Int64) -> Int {
        return min(3, max(0, UserDefaults.standard.integer(forKey: "GhostGram.snow.\(accountId)")))
    }
    public static func setIntensity(_ value: Int, accountId: Int64) {
        UserDefaults.standard.set(min(3, max(0, value)), forKey: "GhostGram.snow.\(accountId)")
        NotificationCenter.default.post(name: changed, object: nil)
    }
}
