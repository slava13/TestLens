enum KeyboardRowNavigator {
    static func destination(
        in visibleRowIDs: [String],
        from currentRowID: String,
        offset: Int
    ) -> String? {
        guard !visibleRowIDs.isEmpty else { return nil }
        guard let currentIndex = visibleRowIDs.firstIndex(of: currentRowID) else {
            return visibleRowIDs.first
        }

        let targetIndex = min(
            max(currentIndex + offset, visibleRowIDs.startIndex),
            visibleRowIDs.index(before: visibleRowIDs.endIndex)
        )
        return visibleRowIDs[targetIndex]
    }
}
