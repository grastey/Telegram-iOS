import Foundation

@main
struct InterfaceVoiceTests {
    static func main() throws {
        let keys = GhostInterface.Section.allCases.flatMap { $0.keys }
        precondition(Set(keys) == Set(GhostInterface.Key.allCases) && keys.count == Set(keys).count)
        for (_, style) in GhostInterface.builtins {
            let copy = try GhostInterface.Snapshot(data: style.encoded())
            precondition(copy == style)
        }
        var custom = GhostInterface.Snapshot()
        for key in keys {
            custom.set(Int.min, for: key)
            precondition(custom.number(key) == key.range.lowerBound)
            custom.set(Int.max, for: key)
            precondition(custom.number(key) == key.range.upperBound)
            custom.set(key.standard, for: key)
        }
        precondition(custom == GhostInterface.Snapshot())
        let bad = Data("{\"version\":1,\"settings\":{\"appScale\":999}}".utf8)
        precondition((try? GhostInterface.Snapshot(data: bad)) == nil)
        let input = (0 ..< 960).map { Int16(12000.0 * sin(Double($0) * 2.0 * Double.pi / 240.0)) }
        for i in GhostVoice.presets.indices {
            var voice = GhostVoice()
            voice.select(i)
            guard let unit = GhostVoiceProcessor(voice) else { fatalError("Engine unavailable") }
            var count = 0, peak = 0
            func capture(_ p: UnsafePointer<Int16>) {
                for j in 0 ..< 960 { peak = max(peak, abs(Int(p[j]))) }
                count += 1
            }
            for _ in 0 ..< 50 {
                try input.withUnsafeBufferPointer { try unit.push($0.baseAddress!, emit: capture) }
            }
            try unit.finish(capture)
            precondition(count == 50 && peak > 100)
        }
        print("Validated \(keys.count) interface settings and all voice effects")
    }
}
