import Foundation

enum ChatLoomStickyHeaderLayout {
    static func stickRows(in items: [HostedRowItem], of cls: AnyClass) -> [Int] {
        var rows: [Int] = []
        for (index, item) in items.enumerated() where type(of: item) == cls {
            rows.append(index)
        }
        return rows
    }
}
