import Foundation

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64 = 827123
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}
precondition(GhostGramBearStyle.all.count == 16)
precondition(GhostGramBearStyle.all.filter { $0.monochrome }.count == 8)
precondition(Set(GhostGramBearStyle.all.map { $0.name }).count == 16)
var random = SeededGenerator()
var monochromes = 0
var seen = Set<Int>()
for _ in 0..<20000 {
    let index = GhostGramBearStyle.roll(using: &random)
    precondition(GhostGramBearStyle.all.indices.contains(index))
    seen.insert(index)
    if GhostGramBearStyle.all[index].monochrome { monochromes += 1 }
}
precondition(seen.count == 16)
precondition((9500...10500).contains(monochromes))

// The bear previews have 16 models and backdrops but only one snowflake pattern.
for current in [-1, 0, 1, 15] {
    precondition(GiftPreviewSelection.next(after: current, count: 0) == 0)
    precondition(GiftPreviewSelection.next(after: current, count: 1) == 0)
}
precondition(GiftPreviewSelection.next(after: 0, count: 2) == 1)
precondition(GiftPreviewSelection.next(after: 1, count: 2) == 0)
var backdropIndex = -1
for _ in 0 ..< 5000 {
    let nextIndex = GiftPreviewSelection.next(after: backdropIndex, count: GhostGramBearStyle.all.count)
    precondition(GhostGramBearStyle.all.indices.contains(nextIndex))
    precondition(nextIndex != backdropIndex)
    precondition(GiftPreviewSelection.next(after: 0, count: 1) == 0)
    backdropIndex = nextIndex
}
precondition((0 ..< 3).contains(GiftPreviewSelection.next(after: 15, count: 3)))
print("PASS: single-pattern bear previews, empty and reduced pools, distinct backdrops")

let first: Int64 = -999001
let second: Int64 = -999002
GhostGramSnowSettings.setIntensity(2, accountId: first)
GhostGramSnowSettings.setIntensity(1, accountId: second)
precondition(GhostGramSnowSettings.intensity(accountId: first) == 2)
precondition(GhostGramSnowSettings.intensity(accountId: second) == 1)
GhostGramSnowSettings.setIntensity(999, accountId: first)
precondition(GhostGramSnowSettings.intensity(accountId: first) == 3)
GhostGramSnowSettings.setIntensity(-2, accountId: first)
precondition(GhostGramSnowSettings.intensity(accountId: first) == 0)
precondition(GhostGramSnowSettings.intensity(accountId: second) == 1)
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.\(first)")
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.\(second)")
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.options.\(first)")
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.options.\(second)")
print("PASS: all 16 models, 50% monochrome distribution, bounded per-account snow settings")

var snowOptions = GhostGramSnowSettings.Options()
snowOptions.wind = -8
snowOptions.size = 99
snowOptions.opacity = Double.nan
snowOptions.density = 0.7
snowOptions.style = 99
GhostGramSnowSettings.setOptions(snowOptions, accountId: first)
let savedSnow = GhostGramSnowSettings.options(accountId: first)
precondition(savedSnow.wind == -1)
precondition(savedSnow.size == 1)
precondition(savedSnow.opacity == 0.5)
precondition(savedSnow.style == 1)
precondition(savedSnow.density == 0.7)
precondition(!GhostGramSnowSettings.options(accountId: second).enabled)
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.options.\(first)")
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.options.\(second)")
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.\(first)")
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.\(second)")
print("PASS: snow control persistence, normalization and account isolation")

// A new optional control must preserve settings written by build 43.
var legacyOptions = GhostGramSnowSettings.Options()
legacyOptions.density = 0.81
legacyOptions.style = 0
let legacyData = try! JSONEncoder().encode(legacyOptions)
var legacyJSON = try! JSONSerialization.jsonObject(with: legacyData) as! [String: Any]
legacyJSON.removeValue(forKey: "animateWithReducedMotion")
UserDefaults.standard.set(try! JSONSerialization.data(withJSONObject: legacyJSON), forKey: "GhostGram.snow.options.\(first)")
let migratedOptions = GhostGramSnowSettings.options(accountId: first)
precondition(migratedOptions.density == 0.81)
precondition(migratedOptions.style == 0)
precondition(migratedOptions.animateWithReducedMotion == nil)
UserDefaults.standard.removeObject(forKey: "GhostGram.snow.options.\(first)")
print("PASS: build 43 snow settings retained with optional Reduce Motion control")
