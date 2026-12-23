import LoomCompiler
import LoomCore
@testable import LoomTools
import XCTest

final class DevInspectorRowsTests: XCTestCase {
    private final class Node {
        let name: String
        var children: [Node]
        var isHidden = false
        var facts: DevInspectorFacts

        init(_ name: String, _ children: [Node] = [], change: (Node) -> Void = { _ in }) {
            (self.name, self.children, facts) = (name, children, DevInspectorFacts(name: name))
            change(self)
        }
    }

    private let walk = DevInspectorRows<Node>(children: { $0.children }, isHidden: { $0.isHidden })

    private func names(_ root: Node, depth: Int = 9, limit: Int = 99) -> [String] {
        walk.rows(from: root, depth: depth, limit: limit) { $0.facts }.compactMap { $0["class"] as? String }
    }

    func testRowsFollowTheTreeWithinItsLimits() {
        let root = Node("a", [Node("b", [Node("c")]), Node("d")])
        XCTAssertEqual(names(root), ["a", "b", "c", "d"])
        XCTAssertEqual(names(root, depth: 1), ["a", "b", "d"])
        XCTAssertEqual(names(root, limit: 3), ["a", "b", "c"])
        XCTAssertEqual(names(root, limit: 0), [])
        XCTAssertEqual(walk.rows(from: root, depth: 9, limit: 9) { $0.facts }.compactMap { $0["depth"] as? Int }, [0, 1, 2, 1])
    }

    func testHiddenAndTransparentViewsAreLeftOutWithTheirChildren() {
        let root = Node("a", [Node("b", [Node("c")]) { $0.isHidden = true }, Node("d", [Node("e")]) { $0.facts.alpha = 0 }, Node("f")])
        XCTAssertEqual(names(root), ["a", "f"])
    }

    func testARowSaysOnlyWhatTheViewHas() throws {
        let page = Node("page", [Node("inner")]) { $0.facts.isDocument = true }
        let field = Node("field") {
            $0.facts.identifier = "name"
            $0.facts.text = String(repeating: "x", count: 250)
            $0.facts.frame = CGRect(x: 1.26, y: -3e9, width: .infinity, height: 5)
        }
        let rows = walk.rows(from: Node("root", [page, field, Node("empty") { $0.facts.text = "" }]), depth: 9, limit: 9) { $0.facts }
        XCTAssertEqual(rows.compactMap { $0["class"] as? String }, ["root", "page", "field", "empty"])
        XCTAssertEqual(rows.map { $0["loom"] as? Bool }, [nil, true, nil, nil])
        XCTAssertEqual(rows.map { $0["axid"] as? String }, [nil, nil, "name", nil])
        XCTAssertEqual(rows.map { ($0["text"] as? String)?.count }, [nil, nil, 200, nil])
        XCTAssertEqual(rows[2]["frame"] as? [Double], [1.3, -1_000_000, 0, 5])
    }

    func testViewsAreFoundUnlessTheyAreHidden() {
        let hidden = Node("hidden", [Node("deep")]) { $0.isHidden = true }
        let root = Node("root", [hidden, Node("b", [Node("deep") { $0.facts.identifier = "second" }])])
        XCTAssertEqual(walk.first(in: root) { $0.name == "deep" }?.facts.identifier, "second")
        XCTAssertNil(walk.first(in: root) { $0.name == "hidden" })
        XCTAssertTrue(walk.first(in: hidden) { $0.name == "hidden" } === hidden)
        XCTAssertEqual(walk.shown(in: root) { $0.name.count > 3 ? $0.name : nil }, ["root", "deep"])
        XCTAssertEqual(walk.shown(in: hidden) { $0.name }, [])
    }

    func testFramesAreMeasuredFromTheTopOfTheWindow() {
        XCTAssertEqual(DevInspectorFrame.fromTop(CGRect(x: 5, y: 10, width: 20, height: 30), height: 100), CGRect(x: 5, y: 60, width: 20, height: 30))
        XCTAssertEqual(DevInspectorFrame.fromTop(CGRect(x: 5, y: 10, width: 20, height: 30), height: nil).minY, 0)
    }

    func testElementsKeepTheirRowsAndTellTheirState() throws {
        let runtime = try LoomRuntime(document: LoomCompiler.compile("""
        VStack { Rect().id("a").frame(width: 1, height: 1); Rect().id("a").frame(width: 2, height: 1); Rect().id("b").disabled(true); Rect().id("c") }
        """, sourceID: "rows.loom"), trust: .app)
        var elements: [Element] = []
        runtime.root.forEachDescendant { if !$0.style.id.isEmpty { elements.append($0) } }
        let named = DevInspectorElements.named(elements)
        XCTAssertEqual(named.count, 3)
        XCTAssertTrue(named["a"] === elements.first)
        let items: [[String: Any]] = [["id": "a", "depth": 1, "frame": [1, 2, 3, 4]], ["id": "b", "depth": 2], ["id": "c", "depth": 3], ["text": "plain", "frame": [1, 2]]]
        let rows = DevInspectorElements.rows(items, depth: 2, named: named, active: named["a"], frame: { $0.offsetBy(dx: 10, dy: 0) }, isVisible: { $0.style.id != "b" })
        XCTAssertEqual(rows.map { $0["id"] as? String }, ["a", "b", nil])
        XCTAssertEqual(rows[0]["frame"] as? [Double], [11, 2, 3, 4])
        XCTAssertEqual(rows[2]["frame"] as? [Int], [1, 2])
        XCTAssertEqual(rows.map { $0["focused"] as? Bool }, [true, nil, nil])
        XCTAssertEqual(rows.map { $0["disabled"] as? Bool }, [nil, true, nil])
        XCTAssertEqual(rows.map { $0["offscreen"] as? Bool }, [nil, true, nil])
    }
}
