import XCTest
@testable import LoomUI

final class DeepRasterSearchTests: XCTestCase {
    private struct Node {
        var deep = false
        var children: [Node] = []
    }

    private func holds(_ node: Node) -> Bool { LoomRasterSpace.holdsDeepRaster(node, children: \.children, isDeep: \.deep) }

    private func nested(_ depth: Int) -> Node { (0 ..< depth).reduce(Node(deep: true)) { node, _ in Node(children: [node]) } }

    func testTheSearchFindsADeepRasterInAnyBranch() {
        XCTAssertFalse(holds(Node(children: [Node(), Node(children: [Node()])])))
        XCTAssertTrue(holds(Node(deep: true)))
        XCTAssertTrue(holds(Node(children: [Node(), Node(children: [Node(), Node(deep: true)])])))
    }

    func testTheSearchStopsBelowSixLevels() {
        XCTAssertTrue(holds(nested(6)))
        XCTAssertFalse(holds(nested(7)))
    }
}
