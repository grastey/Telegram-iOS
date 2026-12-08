import Foundation

public struct GhostGramBearStyle {
    public let name: String
    public let backgroundName: String
    public let inner: Int32
    public let outer: Int32
    public let pattern: Int32
    public let monochrome: Bool
    public static let all: [GhostGramBearStyle] = [
        .init(name: "Silver", backgroundName: "Moonlight", inner: 0x8c9aa7, outer: 0x3b4758, pattern: 0xc1d1dd, monochrome: true),
        .init(name: "Onyx", backgroundName: "Midnight", inner: 0x4d5160, outer: 0x191d2b, pattern: 0x9298af, monochrome: true),
        .init(name: "Ivory", backgroundName: "Vanilla", inner: 0xbaa88c, outer: 0x7d6d57, pattern: 0xffefc9, monochrome: true),
        .init(name: "Rose", backgroundName: "Rosewood", inner: 0xc77799, outer: 0x84445f, pattern: 0xffc5db, monochrome: true),
        .init(name: "Lavender", backgroundName: "Twilight", inner: 0x9687cb, outer: 0x554778, pattern: 0xd9ccff, monochrome: true),
        .init(name: "Ice", backgroundName: "Frost", inner: 0x6cadcb, outer: 0x35647f, pattern: 0xc0efff, monochrome: true),
        .init(name: "Jade", backgroundName: "Evergreen", inner: 0x62a78e, outer: 0x315d53, pattern: 0xb3f4dc, monochrome: true),
        .init(name: "Gold", backgroundName: "Honey", inner: 0xc1984d, outer: 0x7d592c, pattern: 0xffe9a6, monochrome: true),
        .init(name: "Candy", backgroundName: "Aurora", inner: 0xa263bd, outer: 0x4b407f, pattern: 0xf7b7eb, monochrome: false),
        .init(name: "Arctic", backgroundName: "Polar Night", inner: 0x528fba, outer: 0x203c70, pattern: 0xa9dfff, monochrome: false),
        .init(name: "Matcha", backgroundName: "Winter Forest", inner: 0x5a9b7a, outer: 0x244b4d, pattern: 0xc0e7aa, monochrome: false),
        .init(name: "Peach", backgroundName: "Sunset", inner: 0xbd8a80, outer: 0x805563, pattern: 0xffd5af, monochrome: false),
        .init(name: "Cherry", backgroundName: "Velvet", inner: 0xb05b79, outer: 0x652e51, pattern: 0xffb3cc, monochrome: false),
        .init(name: "Blueberry", backgroundName: "Stardust", inner: 0x7874c2, outer: 0x343965, pattern: 0xc4c3ff, monochrome: false),
        .init(name: "Caramel", backgroundName: "Cocoa", inner: 0xa38060, outer: 0x594558, pattern: 0xe8c795, monochrome: false),
        .init(name: "Mint", backgroundName: "Glacier", inner: 0x65b5b0, outer: 0x356477, pattern: 0xc3fff0, monochrome: false)
    ]
    /// Two equally sized pools make monochrome probability exactly one half.
    public static func roll<R: RandomNumberGenerator>(using generator: inout R) -> Int {
        let mono = Bool.random(using: &generator)
        let pool = all.indices.filter { all[$0].monochrome == mono }
        return pool[Int.random(in: 0..<pool.count, using: &generator)]
    }
}
