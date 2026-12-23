import Foundation
import LoomCore

struct DevInspectorFacts {
    var name: String
    var identifier = ""
    var text: String?
    var alpha: CGFloat = 1
    var frame = CGRect.zero
    var isDocument = false
}

struct DevInspectorRows<Node> {
    let children: (Node) -> [Node]
    let isHidden: (Node) -> Bool

    func rows(from root: Node, depth: Int, limit: Int, describe: (Node) -> DevInspectorFacts) -> [[String: Any]] {
        var out: [[String: Any]] = []
        func visit(_ node: Node, _ level: Int) {
            guard out.count < limit, level <= depth, !isHidden(node) else { return }
            let facts = describe(node)
            guard facts.alpha > 0 else { return }
            var item: [String: Any] = ["class": facts.name, "depth": level, "frame": DevInspectorFrame.numbers(facts.frame)]
            if !facts.identifier.isEmpty { item["axid"] = facts.identifier }
            if let text = facts.text, !text.isEmpty { item["text"] = String(text.prefix(200)) }
            if facts.isDocument { item["loom"] = true }
            out.append(item)
            if !facts.isDocument { children(node).forEach { visit($0, level + 1) } }
        }
        visit(root, 0)
        return out
    }

    func shown<Match>(in root: Node, _ match: (Node) -> Match?) -> [Match] {
        guard !isHidden(root) else { return [] }
        return (match(root).map { [$0] } ?? []) + children(root).flatMap { shown(in: $0, match) }
    }

    func first(in root: Node, where matches: (Node) -> Bool) -> Node? {
        if matches(root) { return root }
        for child in children(root) where !isHidden(child) {
            if let found = first(in: child, where: matches) { return found }
        }
        return nil
    }
}

enum DevInspectorFrame {
    static func numbers(_ rect: CGRect) -> [Double] {
        [rect.minX, rect.minY, rect.width, rect.height].map { value in
            value.isFinite ? (Double(max(-1_000_000, min(1_000_000, value))) * 10).rounded() / 10 : 0
        }
    }

    static func fromTop(_ rect: CGRect, height: CGFloat?) -> CGRect {
        CGRect(x: rect.minX, y: (height ?? rect.maxY) - rect.maxY, width: rect.width, height: rect.height)
    }
}

enum DevInspectorElements {
    static func named(_ elements: [Element]) -> [String: Element] {
        Dictionary(elements.map { ($0.style.id, $0) }) { first, _ in first }
    }

    static func rows(_ items: [[String: Any]], depth: Int, named: [String: Element], active: Element?, frame: (CGRect) -> CGRect, isVisible: (Element) -> Bool) -> [[String: Any]] {
        items.compactMap { item in
            if let level = item["depth"] as? Int, level > depth { return nil }
            var item = item
            if let sides = item["frame"] as? [Int], sides.count == 4 {
                item["frame"] = DevInspectorFrame.numbers(frame(CGRect(x: sides[0], y: sides[1], width: sides[2], height: sides[3])))
            }
            if let id = item["id"] as? String, let element = named[id] {
                if element.style.disabled { item["disabled"] = true }
                if element === active { item["focused"] = true }
                if !isVisible(element) { item["offscreen"] = true }
            }
            return item
        }
    }
}
