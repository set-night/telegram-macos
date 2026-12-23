import Foundation

extension Element {
    public var pinnedHeader: (row: Element, dy: CGFloat)? {
        guard let pin = headerPin, pin.dy > 0, let row = lazyRows?[pin.index] else { return nil }
        return (row, pin.dy)
    }

    var headerPin: (index: Int, dy: CGFloat)? {
        guard let headers = stickyRows, !headers.isEmpty, !isConcealed, let list = layoutParent,
              let window = RowWindow(self, in: .zero), window.scroll != nil, !window.horizontal, window.length.isFinite else { return nil }
        let loopEnd = window.start(of: rowCount), end = stickyFixed ? max(loopEnd, list.frame.height - list.style.padding.vertical) : loopEnd
        guard window.top < end, let (index, y) = stickyHeader(top: window.top + stickyTopInset) else { return nil }
        let height = rowHeightList[index]
        return (index, max(0, min(y, end - (LayoutEngine.measured(height) ? height : rowHeightEstimate)) - window.start(of: index)))
    }

    func isStickyRow(_ index: Int) -> Bool {
        guard let headers = stickyRows else { return false }
        var low = 0, high = headers.count
        while low < high {
            let middle = (low + high) / 2
            if headers[middle] < index { low = middle + 1 } else { high = middle }
        }
        return low < headers.count && headers[low] == index
    }
}
