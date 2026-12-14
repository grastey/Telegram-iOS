import Foundation

public enum GhostGramSnowSettings {
    public struct Options: Codable, Equatable {
        public var enabled = true
        public var density = 0.35
        public var size = 0.4
        public var speed = 0.35
        public var wind = 0.0
        public var opacity = 0.65
        public var depth = 0.65
        public var flutter = 0.45
        public var style = 1
        public var color = 0
        public var saveEnergy = true
        public var animateWithReducedMotion: Bool? = nil

        public init() {}

        public mutating func normalize() {
            self.density = Self.unit(self.density)
            self.size = Self.unit(self.size)
            self.speed = Self.unit(self.speed)
            self.wind = self.wind.isFinite ? min(1, max(-1, self.wind)) : 0
            self.opacity = Self.unit(self.opacity)
            self.depth = Self.unit(self.depth)
            self.flutter = Self.unit(self.flutter)
            self.style = min(1, max(0, self.style))
            self.color = min(2, max(0, self.color))
        }

        private static func unit(_ value: Double) -> Double {
            return value.isFinite ? min(1, max(0, value)) : 0.5
        }
    }

    public static let changed = Notification.Name("GhostGram.snow.changed")

    public static func options(accountId: Int64) -> Options {
        if let data = UserDefaults.standard.data(forKey: "GhostGram.snow.options.\(accountId)"),
           var value = try? JSONDecoder().decode(Options.self, from: data) {
            value.normalize()
            return value
        }
        var value = Options()
        let legacy = intensity(accountId: accountId)
        value.enabled = legacy > 0
        value.density = [0.35, 0.2, 0.45, 0.75][legacy]
        return value
    }

    public static func setOptions(_ value: Options, accountId: Int64) {
        var value = value
        value.normalize()
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: "GhostGram.snow.options.\(accountId)")
        let level = value.enabled ? (value.density < 0.3 ? 1 : (value.density < 0.65 ? 2 : 3)) : 0
        UserDefaults.standard.set(level, forKey: "GhostGram.snow.\(accountId)")
        NotificationCenter.default.post(name: changed, object: nil)
    }

    public static func intensity(accountId: Int64) -> Int {
        return min(3, max(0, UserDefaults.standard.integer(forKey: "GhostGram.snow.\(accountId)")))
    }

    public static func setIntensity(_ value: Int, accountId: Int64) {
        let level = min(3, max(0, value))
        var options = self.options(accountId: accountId)
        options.enabled = level > 0
        options.density = [0.35, 0.2, 0.45, 0.75][level]
        self.setOptions(options, accountId: accountId)
    }
}
