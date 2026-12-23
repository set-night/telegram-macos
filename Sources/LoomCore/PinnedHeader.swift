import Foundation

extension Element {
    public var pinnedHeader: (row: Element, dy: CGFloat)? {
        guard let pin = headerPin, pin.dy > 0, let row = lazyRows?[pin.index] else { return nil }
        return (row, pin.dy)
    }

    var headerPin: (index: Int, dy: CGFloat)? {
        guard let headers = stickyRows, !headers.isEmpty, let window = RowWindow(self, in: .zero), window.scroll != nil, !window.horizontal, window.length.isFinite else { return nil }
        let top = window.top + stickyTopInset, end = window.start(of: rowCount)
        guard top < end, let (index, y) = stickyHeader(top: top) else { return nil }
        let start = window.start(of: index), height = rowHeightList[index]
        let last = end - (LayoutEngine.measured(height) ? height : rowHeightEstimate)
        return (index, stickyFixed ? y - start : max(0, min(y, last) - start))
    }
}
