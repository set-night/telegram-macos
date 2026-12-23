import Foundation

enum SidebarRowBackground: Equatable {
    case selection
    case hover

    static let radius: CGFloat = 10

    init?(selected: Bool, hovered: Bool) {
        guard selected || hovered else { return nil }
        self = selected ? .selection : .hover
    }

    static func pill(in bounds: CGRect) -> CGRect? {
        guard bounds.width > 20, bounds.height > 7 else { return nil }
        return bounds.insetBy(dx: 8, dy: 1.5)
    }

    static func hovered(_ row: Int) -> Int? { row >= 0 ? row : nil }
}

struct SidebarItemLook: Equatable {
    enum Tone: Equatable { case selectionText, fadedSelectionText, text, secondary, muted, accent }

    let showsSubtitle: Bool
    let showsDetail: Bool
    let isStrong: Bool
    let title: Tone
    let subtitle: Tone
    let detail: Tone
    let icon: Tone

    init(subtitle text: String, selected: Bool, hovered: Bool) {
        showsSubtitle = selected && !text.isEmpty
        showsDetail = !selected && hovered && !text.isEmpty
        isStrong = selected
        title = selected ? .selectionText : .text
        subtitle = selected ? .fadedSelectionText : .secondary
        detail = selected ? .fadedSelectionText : .muted
        icon = selected ? .selectionText : .accent
    }

    static func toolTip(_ subtitle: String) -> String? { subtitle.isEmpty ? nil : subtitle }
}

struct SidebarSectionLook: Equatable {
    let title: String
    let count: String
    let symbol: String
    let offset: CGFloat

    init(title: String, count: Int, collapsed: Bool, isFirst: Bool) {
        self.title = title.uppercased()
        self.count = "\(count)"
        symbol = collapsed ? "chevron.right" : "chevron.down"
        offset = isFirst ? 1 : 4
    }
}
