public enum GiftPreviewSelection {
    /// Pick a different item in one draw. Empty previews keep a placeholder
    /// index and are never subscripted until items are available.
    public static func next(after current: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        guard (0 ..< count).contains(current) else {
            return Int.random(in: 0 ..< count)
        }
        let index = Int.random(in: 0 ..< (count - 1))
        return index < current ? index : index + 1
    }
}
